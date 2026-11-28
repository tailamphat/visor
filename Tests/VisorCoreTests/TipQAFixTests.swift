import Foundation
import Testing
@testable import VisorCore

/// Epic QA findings on tips: long names keep the number, MCP calls are remembered per
/// project, rows are sized to their text (plus QA's unit cases 14, 21 and 22).
@Suite("Tip QA fixes")
struct TipQAFixTests {
    let calendar = tipCalendar("Asia/Ho_Chi_Minh")
    var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 10))! }
    let shop = "/Users/me/web-shop"
    let long = "extraordinarily-long-skill-name-here"
    let other = "another-long-skill-name-too"
    var known: Set<String> { [long, other, "deploy", "ship"] }

    func xray(total: Int = 30_000, servers: [String]) -> HarnessXRay {
        HarnessXRay(total: total, model: "claude-opus-4-5", prompt: 0, skills: 0, instructions: [],
                    mcp: servers.map { XRayServer(name: $0, tokens: 3_000, tools: 9) }, systemAndTools: total)
    }
    func figma(_ notCalled: Int = 5) -> MCPAdvice {
        MCPAdvice(server: "figma", tokens: 3_000, notCalled: notCalled, sessions: 5, project: "web-shop")
    }

    // MARK: 1. Long names keep the number

    @Test func longNamesKeepTheNumber() throws {
        let tooLong = try #require(Tip.skillTooLong(agent: .claude, project: shop, skill: long, tokens: 640, limit: 150, known: known))
        #expect(tooLong.title == "extraordinarily-long…: description is 640 tokens")
        #expect(tooLong.lead == "extraordinarily-long…")
        #expect(tooLong.titleRest == ": description is 640 tokens")
        #expect(tooLong.fullTitle == "\(long): description is 640 tokens")
        #expect(tooLong.subject == long && tooLong.id.hasSuffix("|\(long)"))

        let unused = try #require(Tip.skillUnused(agent: .claude, project: shop, skill: long, tokens: 120, known: known))
        #expect(unused.titleRest == ": no runs in 30 days" && unused.lead == "extraordinarily-long…")
        let none = try #require(Tip.skillNoDescription(agent: .claude, project: shop, skill: long, known: known))
        #expect(none.title == "extraordinarily-long…: no description")
        let server = try #require(Tip.unusedMCP(agent: .claude, project: shop, server: long, tokens: 9_000, sessions: 5, known: known))
        #expect(server.title == "extraordinarily-long…: unused in 5 sessions")
        #expect(server.fullTitle == "\(long): unused in 5 sessions")

        // Two names share the line: each is cut shorter, and the count stays whole.
        let pair = try #require(Tip.skillOverlap(agent: .claude, project: shop, skill: long, other: other, known: known))
        #expect(pair.title == "extraordinaril… overlaps another-long-s…")
        #expect(pair.lead == "extraordinaril…")
        #expect(pair.fullTitle == "\(long) overlaps \(other)")
        let many = try #require(Tip.skillOverlap(agent: .claude, project: shop, skill: long, others: [other, "deploy", "ship"], known: known))
        #expect(many.title == "extraordinaril… overlaps another-long-s… and 2 more")
        #expect(many.titleRest.hasSuffix("and 2 more"))

        for tip in [tooLong, unused, none, server, pair, many] {
            #expect(tip.title.count <= 52, "\(tip.title)")
            #expect(tip.lead + tip.titleRest == tip.title)
        }
    }

    @Test func shortNamesAreUnchanged() throws {
        let tip = try #require(Tip.skillTooLong(agent: .claude, project: shop, skill: "deploy", tokens: 640, limit: 250, known: known))
        #expect(tip.title == "deploy: description is 640 tokens" && tip.fullTitle == tip.title)
        #expect(tip.lead == "deploy")
        let exactly = String(long.prefix(20))
        #expect(TipName.shown(exactly) == exactly)
        #expect(TipName.shown(long) == "extraordinarily-long…")
        let cold = try #require(Tip.coldCache(agent: .claude, project: shop, restarts: 3, rewrittenTokens: 62_000, windowMinutes: 5))
        #expect(cold.lead == "" && cold.titleRest == cold.title && cold.fullTitle == cold.title)
    }

    // MARK: 2. MCP calls remembered per project

    @Test func mcpCallsSavedTrimmedAndSanitized() throws {
        var state = TipsState()
        state.recordCall(tool: "mcp__figma__get_file", project: shop, known: ["figma", "linear"], now: now, calendar: calendar)
        state.recordCall(tool: "mcp__notion__search", project: shop, known: ["figma"], now: now, calendar: calendar)
        state.recordCall(tool: "Bash", project: shop, known: ["figma"], now: now, calendar: calendar)
        state.recordCall(tool: "mcp__figma__get_file", project: "relative", known: ["figma"], now: now, calendar: calendar)
        #expect(state.calledServers(project: shop, now: now, calendar: calendar) == ["figma"])
        #expect(state.mcpCalls == [shop: ["figma": "2026-11-28"]])

        // Saved and loaded again (a restart).
        let data = try JSONEncoder().encode(state)
        let loaded = try JSONDecoder().decode(TipsState.self, from: data)
        #expect(loaded == state)

        // Kept for the window like skill runs, then dropped.
        let later = calendar.date(byAdding: .day, value: TipsState.runDays, to: now)!
        #expect(loaded.calledServers(project: shop, now: later, calendar: calendar).isEmpty)
        var trimmed = loaded
        trimmed.trim(now: later, calendar: calendar)
        #expect(trimmed.mcpCalls.isEmpty)
    }

    @Test func mcpCallsRefuseBadNamesAndFiles() throws {
        var state = TipsState()
        // Built from parts at run time: never a literal key in the repo.
        let shaped = ["ghp", "_", String(repeating: "aB3", count: 12)].joined()
        state.recordCall(tool: "mcp__\(shaped)__x", project: shop, known: [shaped], now: now, calendar: calendar)
        state.recordCall(tool: "mcp__a b__x", project: shop, known: ["a b"], now: now, calendar: calendar)
        #expect(state.mcpCalls.isEmpty)

        let json: [String: Any] = ["mcpCalls": [
            "relative": ["figma": "2026-11-28"],
            shop: ["figma": "not a day", "a b": "2026-11-28", "linear": "2026-11-28", "github": "2027-03-01"],
        ]]
        let decoded = try JSONDecoder().decode(TipsState.self, from: JSONSerialization.data(withJSONObject: json))
        var clean = decoded
        clean.sanitize(now: now, calendar: calendar)
        #expect(clean.mcpCalls == [shop: ["linear": "2026-11-28"]])

        var capped = TipsState()
        let many = Set((0..<150).map { "s\($0)" })
        for name in many.sorted() {
            capped.recordCall(tool: "mcp__\(name)__x", project: shop, known: many, now: now, calendar: calendar)
        }
        #expect((capped.mcpCalls[shop]?.count ?? 0) == TipsState.maxServers)
        for i in 0..<120 {
            capped.recordCall(tool: "mcp__figma__x", project: "/Users/me/p\(i)", known: ["figma"], now: now, calendar: calendar)
        }
        #expect(capped.mcpCalls.count == TipsState.maxProjects)
    }

    @Test func calledServerStaysOffAfterRestart() throws {
        let sessions = [TipSession(id: "a", agent: .claude, cwd: shop, xray: xray(servers: ["figma"]))]
        let before = TipSources.projects(sessions: sessions, ledger: ColdRestartLedger(), copilot: [:], advice: ["a": [figma()]],
                                         now: now, calendar: calendar)
        #expect(TipSignals.tips(before).compactMap(\.subject) == ["figma"])

        var state = TipsState()
        state.recordCall(tool: "mcp__figma__get_file", project: shop, known: TipSources.mcpNames(sessions), now: now, calendar: calendar)
        // After a restart the scan of earlier transcripts finds figma unused again.
        let reloaded = try JSONDecoder().decode(TipsState.self, from: JSONEncoder().encode(state))
        let after = TipSources.projects(sessions: sessions, ledger: ColdRestartLedger(), copilot: [:], advice: ["a": [figma()]],
                                        state: reloaded, now: now, calendar: calendar)
        #expect(TipSignals.tips(after).isEmpty)
        // Another project is not affected.
        let octo = [TipSession(id: "o", agent: .claude, cwd: "/Users/me/octocat", xray: xray(servers: ["figma"]))]
        let elsewhere = TipSources.projects(sessions: octo, ledger: ColdRestartLedger(), copilot: [:], advice: ["o": [figma()]],
                                            state: reloaded, now: now, calendar: calendar)
        #expect(TipSignals.tips(elsewhere).compactMap(\.subject) == ["figma"])
    }

    /// Rule: a project's unused-server tip shows when any live Claude session there has
    /// advice for a server its own X-ray lists, whichever session is biggest; a session
    /// without the server neither hides nor makes the tip.
    @Test func secondSessionNeitherHidesNorCreates() {
        let a = TipSession(id: "a", agent: .claude, cwd: shop, xray: xray(total: 30_000, servers: ["figma"]))
        let b = TipSession(id: "b", agent: .claude, cwd: shop, xray: xray(total: 90_000, servers: ["linear"]))
        let both = TipSources.projects(sessions: [a, b], ledger: ColdRestartLedger(), copilot: [:], advice: ["a": [figma()]],
                                       now: now, calendar: calendar)
        #expect(TipSignals.tips(both).compactMap(\.subject) == ["figma"])
        // Advice naming a server its own session doesn't list is ignored.
        let stray = TipSources.projects(sessions: [b], ledger: ColdRestartLedger(), copilot: [:], advice: ["b": [figma()]],
                                        now: now, calendar: calendar)
        #expect(TipSignals.tips(stray).isEmpty)
        #expect(TipSources.mcpNames([a, b]) == ["figma", "linear"])
    }

    // MARK: 3. Rows sized to their text

    @Test func rowsSizedToMeasuredText() throws {
        let tip = try #require(Tip.heavyInstructions(agent: .copilot, project: "/Users/me/cop-proj", tokens: 11_000, files: 2))
        let text = "cop-proj · " + tip.step
        #expect(text.count == 78)  // over the old 70-character guess, yet one line on screen
        let narrow: (String) -> Double = { Double($0.count) * 4.6 }  // 354 pt: fits 360
        let wide: (String) -> Double = { Double($0.count) * 5 }  // 385 pt: wraps
        let one = try #require(TipsPanel.make(tips: [tip], state: TipsState(), skills: nil, now: now, calendar: calendar, width: narrow))
        #expect(one.rows.first?.stepLines == 1)
        #expect(one.tipsHeight(expanded: false) == 16 + 18 + 2 + 14)
        let two = try #require(TipsPanel.make(tips: [tip], state: TipsState(), skills: nil, now: now, calendar: calendar, width: wide))
        #expect(two.rows.first?.stepLines == 2)
        #expect(two.tipsHeight(expanded: false) == 16 + 18 + 2 + 28)
        // A step too long for two lines still takes two (the view cuts the tail, never the row).
        let huge: (String) -> Double = { _ in 5_000 }
        let capped = try #require(TipsPanel.make(tips: [tip], state: TipsState(), skills: nil, now: now, calendar: calendar, width: huge))
        #expect(capped.rows.first?.stepLines == 2)
        #expect(TipRow.stepWidth == 360)
    }

    @Test func publisherPassesTheMeasure() throws {
        let tip = try #require(Tip.heavyInstructions(agent: .copilot, project: "/Users/me/cop-proj", tokens: 11_000, files: 2))
        var publisher = TipsPublisher()
        let panel = publisher.update(tips: [tip], state: TipsState(), skills: nil, now: now, calendar: calendar,
                                     width: { Double($0.count) * 4.6 })
        #expect(panel??.rows.first?.stepLines == 1)
    }

    // MARK: QA unit cases

    /// Case 22: a 40-character project folder is cut, and the title keeps its number.
    @Test func longProjectNameIsCut() throws {
        let folder = "/Users/me/" + String(repeating: "customer-analytics-", count: 2) + "pipe"
        let tip = try #require(Tip.skillTooLong(agent: .claude, project: folder, skill: long, tokens: 640, limit: 150, known: known))
        let panel = try #require(TipsPanel.make(tips: [tip], state: TipsState(), skills: nil, now: now, calendar: calendar))
        let row = try #require(panel.rows.first)
        #expect(row.project == "customer-analyt…")
        #expect(row.tip.titleRest.contains("640 tokens"))
    }

    /// Case 14: a `/deploy` command and its Skill hook are one run, whichever comes first;
    /// a later run counts again.
    @Test func slashFirstThenHookCountsOnce() {
        var dedupe = SkillRunDedupe()
        var state = TipsState()
        let t = now
        for (at, source) in [(t, SkillRunDedupe.Source.slash), (t.addingTimeInterval(2), .hook),
                             (t.addingTimeInterval(300), .hook), (t.addingTimeInterval(301), .slash)]
            where dedupe.admit(session: "s1", skill: "deploy", at: at, from: source) {
            state.recordRun(skill: "deploy", project: shop, known: known, now: at, calendar: calendar)
        }
        #expect(state.runs(skill: "deploy", project: shop) == 2)
    }

    /// Case 21: a garbage tips file starts empty and the next change writes a valid one.
    @Test func corruptFileStartsEmptyAndIsRewritten() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tips-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("tips-debug.json")
        try Data("\u{0}garbage{{[".utf8).write(to: url)
        let now = self.now
        let store = TipsStore(url: url, delay: 0, now: { now }, calendar: calendar)
        #expect(store.state == TipsState())
        store.update { TipRules.turnOff(.coldCache, in: &$0) }
        store.flush()
        let data = try Data(contentsOf: url)
        let decoded = try JSONDecoder().decode(TipsState.self, from: data)
        #expect(decoded.off == [.coldCache])
    }
}
