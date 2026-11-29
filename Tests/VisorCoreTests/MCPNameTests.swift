import Foundation
import Testing
@testable import VisorCore

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

/// Key-shaped names, built from parts at run time so no key sits in the source.
/// Never printed: every check on them is a Bool.
private enum Shaped {
    static func join(_ parts: String...) -> String { parts.joined() }
    static var github: String { join("gh", "p_", String(repeating: "Ab1", count: 12)) }
    static var github2: String { join("gh", "o_", String(repeating: "Cd2", count: 12)) }
    static var openai: String { join("sk", "-", "proj-", String(repeating: "Xy7", count: 14)) }
    static var slack: String { join("xo", "xb-", "1234567890", "-", String(repeating: "Ab3", count: 5)) }
    static var aws: String { join("AK", "IA", "ABCDEFGHIJ", "KLMNOP") }
    static var opaque: String { String(repeating: "a1f0", count: 8) }
    static var anthropic: String { join("sk", "-ant-", String(repeating: "Ab3-", count: 21)) }
    static var all: [String] { [github, openai, slack, aws, opaque] }
    /// 21 characters mixing cases and digits, no known prefix, after a word and a space.
    static var spaced: String { join("docs ", "Q7wE9rT2", "yU4iO6pA", "8sDfG") }
}

private func event(_ name: String, _ tool: String, cwd: String = "/Users/me/web-shop", provider: String = "claude") -> HookMessage {
    var message = HookMessage(event: name, pid: 1, payload: ["session_id": "s1", "cwd": cwd, "tool_name": tool])
    message.provider = provider
    return message
}

private func texts(_ summary: MCPSummary) -> [String] {
    [summary.line, summary.detail] + summary.rows.flatMap { [$0.server, $0.stateText] + $0.tools }
}

private enum Line {
    static func attachment(_ body: [String: Any]) -> String {
        String(decoding: try! JSONSerialization.data(withJSONObject: ["type": "attachment", "attachment": body]), as: UTF8.self)
    }
    static func tools(_ names: [String]) -> String {
        attachment(["type": "deferred_tools_delta", "addedNames": names, "addedLines": names.map { $0 + String(repeating: " ", count: 2000) },
                    "removedNames": [], "surfacedDefinitions": []])
    }
    static func blocks(_ names: [String], _ texts: [String]) -> String {
        attachment(["type": "mcp_instructions_delta", "addedNames": names, "addedBlocks": texts, "removedNames": []])
    }
    static let reply = #"{"type":"assistant","message":{"model":"claude-opus-4-5","usage":{"input_tokens":2,"cache_creation_input_tokens":40000,"cache_read_input_tokens":10000}}}"#
}

private func xray(_ lines: [String]) -> HarnessXRay? {
    var scanner = XRayScanner()
    scanner.ingest(Data(lines.map { $0 + "\n" }.joined().utf8))
    return scanner.result
}

/// Every check in this suite goes through these: the macro would print the values of the
/// checked expression on failure, which here can hold a run-time key. A plain Bool or a
/// missing value is all a failure ever shows.
private func ok(_ passed: Bool, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(passed, sourceLocation: sourceLocation)
}

private struct Missing: Error {}

private func need<T>(_ value: T?, sourceLocation: SourceLocation = #_sourceLocation) throws -> T {
    guard let value else {
        Issue.record("missing value", sourceLocation: sourceLocation)
        throw Missing()
    }
    return value
}

@Suite("MCP name screening")
struct MCPNameTests {
    @Test func hookServerScreened() {
        for raw in Shaped.all {
            var stats = MCPStats()
            stats.record(event("PostToolUse", "mcp__\(raw)__list"), at: t0)
            ok(stats.servers.count == 1)
            ok(!stats.servers.keys.contains { $0.contains(raw) })
            ok(stats.servers.keys.allSatisfy(MCPName.isHidden))
            ok(stats.servers.keys.allSatisfy { MCPName.label($0).hasPrefix("hidden ") })
        }
        // Copilot's dashed form, with the raw name configured.
        var copilot = MCPStats()
        let raw = Shaped.slack
        copilot.record(event("PostToolUse", raw + "-list", provider: "copilot"), configured: [raw], at: t0)
        ok(copilot.servers.count == 1)
        ok(!copilot.servers.keys.contains { $0.contains(raw) })
        ok(MCPName.label(copilot.servers.keys.first ?? "") == "hidden Slack token")
        ok(MCPName.label(MCPName.screen(Shaped.github)) == "hidden GitHub token")
        ok(MCPName.label(MCPName.screen(Shaped.opaque)) == "hidden name")
        ok(MCPName.isKeyShaped(Shaped.anthropic))
    }

    @Test func configNamesScreened() {
        let raw = Shaped.github
        let json = Data(#"{"mcpServers":{"figma":{},"\#(raw)":{"command":"x"}}}"#.utf8)
        let toml = Data("[mcp_servers.context7]\ncommand = \"x\"\n[mcp_servers.\(raw)]\ncommand = \"y\"\n".utf8)
        let claude = Data(#"{"mcpServers":{"\#(raw)":{}},"projects":{"/Users/me/web-shop":{"mcpServers":{"\#(raw)":{},"linear":{}}}}}"#.utf8)
        let config = MCPConfig.claudeConfig(claude) ?? MCPConfig.ClaudeConfig()
        let groups = [MCPConfig.serverNames(json, key: "mcpServers"), MCPConfig.codexTOML(toml),
                      config.global, config.projects.values.flatMap { $0 }]
        for names in groups {
            let screened = names.map(MCPName.screen)
            ok(!screened.contains { $0.contains(raw) })
            ok(screened.contains(where: MCPName.isHidden))
        }
        ok(MCPConfig.serverNames(json, key: "mcpServers").map(MCPName.screen).contains("figma"))
        ok(MCPConfig.codexTOML(toml).map(MCPName.screen).contains("context7"))

        // read() makes every ref through refs(), which screens.
        let refs = MCPConfig.refs("Claude Code", .global, MCPConfig.serverNames(json, key: "mcpServers"))
        ok(refs.count == 2)
        ok(!refs.contains { $0.name.contains(raw) })
        ok(refs.contains { $0.name == "figma" })
    }

    @Test func toolScreened() throws {
        var stats = MCPStats()
        let raw = Shaped.github
        stats.record(event("PostToolUse", "mcp__figma__\(raw)"), at: t0)
        stats.record(event("PostToolUse", "mcp__figma__get_code"), at: t0)
        ok(stats.servers.keys.sorted() == ["figma"])
        let top = stats.topTools(server: "figma").map(\.tool)
        ok(!top.contains { $0.contains(raw) })
        ok(top.contains(MCPName.hiddenTool))
        let summary = try need(MCPSummary.make(health: stats.health(configured: [], now: t0), failures: []))
        ok(summary.rows[0].server == "figma")
        ok(summary.rows[0].tools.contains(MCPName.hiddenTool))
        ok(!texts(summary).contains { $0.contains(raw) })
    }

    @Test func summaryNeverHoldsKey() throws {
        for raw in Shaped.all + [Shaped.anthropic] {
            var stats = MCPStats()
            stats.record(event("PostToolUse", "mcp__figma__x"), at: t0)
            stats.record(event("PostToolUseFailure", "mcp__\(raw)__list"), at: t0)
            stats.record(event("PostToolUseFailure", "mcp__\(raw)__list"), at: t0 + 1)
            let configured = [MCPServerRef(agent: "Claude Code", scope: .global, name: MCPName.screen(raw))]
            let summary = try need(MCPSummary.make(health: stats.health(configured: configured, now: t0 + 2),
                                                       failures: stats.failureSummary(now: t0 + 2)))
            ok(!texts(summary).contains { $0.contains(raw) })
            ok(!texts(summary).contains { $0.contains("\u{1}") })
        }
        var stats = MCPStats()
        stats.record(event("PostToolUseFailure", "mcp__\(Shaped.github)__list"), at: t0)
        stats.record(event("PostToolUseFailure", "mcp__\(Shaped.github)__list"), at: t0 + 1)
        let summary = try need(MCPSummary.make(health: stats.health(configured: [], now: t0 + 2),
                                                   failures: stats.failureSummary(now: t0 + 2)))
        ok(summary.line == "MCP 1 · hidden GitHub token failed 2x in web-shop")
    }

    @Test func hiddenCountedAndDistinct() throws {
        var stats = MCPStats()
        for server in [Shaped.github, Shaped.github2, "figma", "context7"] {
            stats.record(event("PostToolUse", "mcp__\(server)__x"), at: t0)
        }
        let summary = try need(MCPSummary.make(health: stats.health(configured: [], now: t0), failures: []))
        ok(summary.count == 4)
        ok(summary.rows.count == 4)
        let hidden = summary.rows.filter { MCPName.isHidden($0.id) }
        ok(hidden.count == 2)
        ok(Set(hidden.map(\.id)).count == 2)
        ok(Set(summary.rows.map(\.id)).count == 4)
        ok(summary.line == "MCP 4 · all working")
    }

    @Test func hiddenJoinsConfigAndCalls() throws {
        let raw = Shaped.github
        var stats = MCPStats()
        stats.record(event("PostToolUse", "mcp__\(raw)__x"), at: t0)
        let configured = [MCPServerRef(agent: "Codex CLI", scope: .global, name: MCPName.screen(raw))]
        let summary = try need(MCPSummary.make(health: stats.health(configured: configured, now: t0), failures: []))
        ok(summary.count == 1)
        ok(summary.rows[0].state == .working)
        ok(summary.rows[0].agents == ["Claude Code", "Codex CLI"])
        ok(summary.rows[0].server == "hidden GitHub token")
    }

    @Test func normalNamesUnchanged() {
        for name in ["figma", "github", "context7", "my-server", "acme.ghe.com", "claude.ai Figma", "claude_ai_Figma", "café-tools",
                     "octocat-docs", "get_screenshot"] {
            ok(!MCPName.isKeyShaped(name))
            ok(MCPName.screen(name) == name)
            ok(MCPName.label(name) == name)
            ok(!MCPName.isHidden(name))
        }
        var stats = MCPStats()
        stats.record(event("PostToolUse", "mcp__claude_ai_Figma__get_code"), at: t0)
        ok(stats.servers.keys.sorted() == ["claude_ai_Figma"])
        ok(stats.topTools(server: "claude_ai_Figma").map(\.tool) == ["get_code"])
    }

    @Test func projectWithKeyDropped() throws {
        var stats = MCPStats()
        let cwd = "/Users/me/" + Shaped.github
        stats.record(event("PostToolUseFailure", "mcp__figma__x", cwd: cwd), at: t0)
        let summary = try need(MCPSummary.make(health: stats.health(configured: [], now: t0), failures: stats.failureSummary(now: t0)))
        ok(summary.rows[0].stateText == "failed 1x")
        ok(!texts(summary).contains { $0.contains(Shaped.github) })
    }

    @Test func xrayServerScreened() throws {
        let raw = Shaped.github
        let result = try need(xray([Line.tools(["mcp__\(raw)__a", "mcp__\(raw)__b", "mcp__figma__x"]),
                                        Line.blocks([Shaped.openai], [String(repeating: "x", count: 4000)]), Line.reply]))
        ok(!result.mcp.contains { $0.name.contains(raw) || $0.name.contains(Shaped.openai) })
        ok(result.mcp.count == 3)
        let hidden = try need(result.mcp.first { $0.name == "hidden GitHub token" })
        ok(hidden.tools == 2)
        let figma = try need(result.mcp.first { $0.name == "figma" })
        ok(hidden.tokens > figma.tokens)
        ok(result.mcp.contains { $0.name == "hidden OpenAI key" })
        ok(!result.rows.contains { $0.title.contains(raw) })
        ok(result.rows.contains { $0.title == "MCP: hidden GitHub token" })
    }

    @Test func xrayAdviceNeverHoldsKey() throws {
        let raw = Shaped.github
        let result = try need(xray([Line.tools(["mcp__\(raw)__a", "mcp__figma__x"]), Line.reply]))
        let help = HarnessSummary.help("web-shop", result)
        ok(!help.contains(raw))
        ok(help.contains("hidden GitHub token"))
        ok(!result.rows.contains { $0.title.contains(raw) })
        // An X-ray saved before screening is screened as it loads (encoded in memory only).
        var old = result
        old.mcp[0].name = raw
        let loaded = try JSONDecoder().decode(HarnessXRay.self, from: JSONEncoder().encode(old))
        ok(!loaded.mcp.contains { $0.name.contains(raw) })
        ok(!loaded.rows.contains { $0.title.contains(raw) })
        ok(loaded.mcp.contains { $0.name == "figma" })
    }

    @Test func hiddenServerNoTip() throws {
        let raw = Shaped.github
        let result = try need(xray([Line.tools(["mcp__\(raw)__a", "mcp__\(raw)__b"]), Line.reply]))
        let key = XRayScanner.key(result.mcp[0].name)
        let past = (0..<4).map { _ in PastSession(servers: [key: 5000], called: []) }
        let advice = MCPAdvice.all(current: result, project: "web-shop", past: past)
        var signals = ProjectSignals(project: "/Users/me/web-shop")
        signals.claudeXRay = result
        signals.mcpAdvice = advice + [MCPAdvice(server: "hidden GitHub token", tokens: 5000, notCalled: 4, sessions: 4, project: "web-shop")]
        signals.mcpKnown = ["hidden_GitHub_token"]
        let tips = TipSignals.tips([signals])
        ok(!tips.contains { $0.kind == .unusedMCP })
        ok(!tips.contains { ($0.subject ?? "").contains(raw) || $0.fullTitle.contains(raw) })
        ok(!tips.contains { MCPName.isLabel($0.subject ?? "") })
    }

    @Test func tipsStoreRefusesKeyServer() {
        var state = TipsState()
        let raw = Shaped.github
        state.recordCall(tool: "mcp__\(raw)__list", project: "/Users/me/web-shop", known: [raw], now: t0, calendar: Calendar(identifier: .gregorian))
        ok(state.mcpCalls.isEmpty)
    }

    // Gate fixes

    @Test func segmentRuleCatchesSpacedToken() {
        ok(MCPName.isKeyShaped(Shaped.spaced))
        ok(MCPName.isHidden(MCPName.screen(Shaped.spaced)))
        ok(!MCPName.isKeyShaped("claude.ai Figma"))
        ok(!MCPName.isKeyShaped("Acme Docs v2"))
    }

    @Test func spacedConfigNameJoinsItsHookForm() throws {
        let raw = Shaped.spaced
        let hookForm = MCPTool.sanitised(raw)
        ok(MCPName.screen(raw) == MCPName.screen(hookForm))
        var stats = MCPStats()
        stats.record(event("PostToolUse", "mcp__\(hookForm)__x"), at: t0)
        let configured = [MCPServerRef(agent: "Claude Code", scope: .global, name: MCPName.screen(raw))]
        let summary = try need(MCPSummary.make(health: stats.health(configured: configured, now: t0), failures: []))
        ok(summary.count == 1)
        ok(summary.rows[0].state == .working)
        ok(!texts(summary).contains { $0.contains(raw) || $0.contains(hookForm) })
    }

    @Test func copilotCallJoinsHiddenConfiguredServer() {
        let raw = Shaped.github
        let configured: Set<String> = [MCPName.screen(raw), "figma"]
        var stats = MCPStats()
        stats.record(event("PostToolUse", raw + "-list_issues", provider: "copilot"), configured: configured, at: t0)
        ok(stats.servers.keys.sorted() == [MCPName.screen(raw)])
        ok(stats.topTools(server: MCPName.screen(raw)).map(\.tool) == ["list_issues"])
        // A configured name holding "__" still joins with a Claude call.
        let doubled = Shaped.github + "__docs"
        let parsed = MCPTool.parse("mcp__\(doubled)__x", provider: "claude", configured: [MCPName.screen(doubled)])
        ok(parsed?.tool == "x")
        ok(parsed.map { MCPName.screen($0.server) == MCPName.screen(doubled) } == true)
    }

    @Test func boardAndSavedSessionsNeverHoldKey() throws {
        let raw = Shaped.github
        let tool = "mcp__\(raw)__list"
        var board = AgentBoard()
        let base = #""session_id":"s1","cwd":"/Users/me/web-shop""#
        board.apply(hook("SessionStart", "{\(base)}"))
        board.apply(hook("PreToolUse", #"{\#(base),"tool_name":"\#(tool)","tool_input":{"q":"x"}}"#))
        let working = try board.saved()
        ok(!String(decoding: working, as: UTF8.self).contains(raw))
        ok(!board.sessions.contains { SessionText.detail($0).contains(raw) })
        board.apply(hook("PermissionRequest", #"{\#(base),"tool_name":"\#(tool)","tool_input":{"q":"x"}}"#))
        ok(!String(decoding: try board.saved(), as: UTF8.self).contains(raw))
        ok(AgentBoard.describe(tool: tool, input: [:]).contains("hidden GitHub token"))
        ok(AgentBoard.describe(tool: "mcp__figma__get_code", input: [:]) == "mcp__figma__get_code")
        ok(!StuckWatch.label(tool: tool, input: ["file_path": "/Users/me/a.txt"]).contains(raw))
    }

    @Test func approvalShowsScreenedToolButKeepsRaw() throws {
        let raw = Shaped.github
        let tool = "mcp__\(raw)__list"
        let message = hook("PermissionRequest", #"{"session_id":"s1","cwd":"/Users/me/web-shop","tool_name":"\#(tool)","tool_input":{"q":"x"},"permission_suggestions":[{"type":"addRules","rules":[{"toolName":"\#(tool)"}]}]}"#)
        let request = try need(ApprovalRequest(message))
        // What is approved, matched and replied is unchanged.
        ok(request.tool == tool)
        ok(request.alwaysAllowLabel.map { $0.hasPrefix("mcp__") } == true)
        ok(!request.shownAction.contains(raw))
        ok(request.shownAction.contains("hidden GitHub token"))
        ok(!(request.shownAlwaysAllowLabel ?? "").contains(String(raw.prefix(12))))
    }

    // QA cases

    /// QA 14: nothing Visor writes to disk or logs from these events holds the raw name.
    @Test func approvalLogAndSavedStateNeverHoldKey() throws {
        for raw in Shaped.all {
            let tool = "mcp__\(raw)__push"
            let message = hook("PermissionRequest", #"{"session_id":"s1","cwd":"/Users/me/web-shop","tool_name":"\#(tool)","tool_input":{}}"#)
            let request = try need(ApprovalRequest(message))
            for outcome in ["card", "allowed in notch", "denied in notch"] {
                // Bools only: a failure must never print the line.
                let line = ApprovalLog.line(request, outcome, at: t0)
                let leaked = line.contains(raw), labelled = line.contains("mcp__hidden ")
                ok(!leaked)
                ok(labelled)
            }
            // The request itself still carries the tool for the decision and the reply.
            let kept = request.tool == tool
            ok(kept)
            var board = AgentBoard()
            board.apply(message)
            let saved = String(decoding: try board.saved(), as: UTF8.self).contains(raw)
            ok(!saved)
            var state = TipsState()
            state.recordCall(tool: tool, project: "/Users/me/web-shop", known: [raw], now: t0, calendar: Calendar(identifier: .gregorian))
            let tips = String(decoding: try JSONEncoder().encode(state), as: UTF8.self).contains(raw)
            ok(!tips)
        }
        // A key-shaped folder name is not logged either.
        let folder = hook("PermissionRequest", #"{"session_id":"s1","cwd":"/Users/me/\#(Shaped.github)","tool_name":"Bash","tool_input":{}}"#)
        let request = try need(ApprovalRequest(folder))
        let folderLeaked = ApprovalLog.line(request, "card", at: t0).contains(Shaped.github)
        ok(!folderLeaked)
        // Normal names log as before.
        let normal = try need(ApprovalRequest(hook("PermissionRequest", #"{"session_id":"s1","cwd":"/Users/me/web-shop","tool_name":"mcp__figma__get_code"}"#)))
        ok(ApprovalLog.line(normal, "card", at: t0).contains("web-shop mcp__figma__get_code: card"))
    }

    /// QA 22: short hex-like and other plain names stay shown.
    @Test func shortHexLikeNamesStayShown() {
        for name in ["deadbeef", "cafe", "abc123", "a1b2c3d4", "sha256-tools", "v2", "x86_64", "s3-docs", "base64"] {
            ok(!MCPName.isKeyShaped(name))
            ok(MCPName.screen(name) == name)
            ok(MCPName.shownTool("mcp__\(name)__list") == "mcp__\(name)__list")
        }
    }
}
