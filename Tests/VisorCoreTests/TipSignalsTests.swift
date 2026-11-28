import Foundation
import Testing
@testable import VisorCore

private func xray(instructions: [Int] = [], servers: [(String, Int)] = []) -> HarnessXRay {
    HarnessXRay(total: 60_000, model: "claude-opus-4-5", prompt: 100, skills: 1_000,
                instructions: instructions.enumerated().map { XRayFile(path: "/Users/me/shop/CLAUDE\($0.offset).md", tokens: $0.element) },
                mcp: servers.map { XRayServer(name: $0.0, tokens: $0.1, tools: 3) }, systemAndTools: 10_000)
}

private func advice(_ server: String, tokens: Int = 12_000, notCalled: Int = 5) -> MCPAdvice {
    MCPAdvice(server: server, tokens: tokens, notCalled: notCalled, sessions: 5, project: "shop")
}

private let shop = "/Users/me/shop"

@Suite("Tip signals")
struct TipSignalsTests {
    @Test func coldCacheFromThreeRestarts() throws {
        var signals = ProjectSignals(project: shop)
        signals.cold = ColdTally(restarts: 2, tokens: 124_000, longWindow: false)
        #expect(TipSignals.tips([signals]).isEmpty)
        signals.cold = ColdTally(restarts: 3, tokens: 186_000, longWindow: false)
        let tip = try #require(TipSignals.tips([signals]).first)
        #expect(tip.kind == .coldCache && tip.agent == .claude && tip.project == shop)
        #expect(tip.numbers == [3, 62_000, 5])
        #expect(tip.title == "Cache went cold 3 times today")
        #expect(tip.step == "Each restart rewrote 62k tokens. Replies more than 5 min apart start cold.")
    }

    @Test func coldWindowFromToolFacts() throws {
        var signals = ProjectSignals(project: shop)
        signals.cold = ColdTally(restarts: 4, tokens: 400_000, longWindow: true)
        let tip = try #require(TipSignals.tips([signals]).first)
        #expect(tip.numbers.last == 60)
        let usage = TokenUsage(model: "claude-opus-4-5", timestamp: Date())
        #expect(CacheClock.window(for: usage) == ToolFacts.seconds(.claude, .cacheWindowDefault))
        var long = usage
        long.cacheWrite1h = 1
        #expect(CacheClock.window(for: long) == ToolFacts.seconds(.claude, .cacheWindowLong))
    }

    @Test func claudeInstructionsOverEightK() throws {
        var signals = ProjectSignals(project: shop)
        signals.claudeXRay = xray(instructions: [5_000, 3_000])
        #expect(TipSignals.tips([signals]).isEmpty)
        signals.claudeXRay = xray(instructions: [5_000, 3_000, 1])
        let tip = try #require(TipSignals.tips([signals]).first)
        #expect(tip.kind == .heavyInstructions && tip.agent == .claude && tip.numbers == [8_001, 3])
    }

    @Test func copilotInstructionsOver32KB() throws {
        var signals = ProjectSignals(project: shop)
        signals.copilotInstructions = CopilotInstructionSize(bytes: 32_768, files: 2)
        #expect(TipSignals.tips([signals]).isEmpty)
        signals.copilotInstructions = CopilotInstructionSize(bytes: 40_000, files: 2)
        let tip = try #require(TipSignals.tips([signals]).first)
        #expect(tip.kind == .heavyInstructions && tip.agent == .copilot && tip.numbers == [10_000, 2])
    }

    @Test func copilotScopedFilesDontCount() {
        var signals = ProjectSignals(project: shop)
        // Path-scoped files load only for matching files, so they never reach the threshold.
        signals.copilotInstructions = CopilotInstructionSize(bytes: 10_000, files: 1, scopedBytes: 90_000, scopedFiles: 4)
        #expect(TipSignals.tips([signals]).isEmpty)
    }

    @Test func unusedMCPOnePerServer() {
        var signals = ProjectSignals(project: shop)
        signals.claudeXRay = xray(servers: [("octocat-docs", 12_000), ("claude.ai Docs", 4_000)])
        signals.mcpAdvice = [advice("octocat-docs"), advice("claude.ai Docs", tokens: 4_000)]
        let tips = TipSignals.tips([signals])
        #expect(tips.map(\.subject) == ["claude_ai_Docs", "octocat-docs"])
        #expect(tips.allSatisfy { $0.kind == .unusedMCP && $0.agent == .claude })
    }

    @Test func unusedMCPCountsSessionsNotCalled() throws {
        var signals = ProjectSignals(project: shop)
        signals.claudeXRay = xray(servers: [("octocat-docs", 12_000)])
        signals.mcpAdvice = [advice("octocat-docs", notCalled: 4)]
        let tip = try #require(TipSignals.tips([signals]).first)
        #expect(tip.numbers == [12_000, 4] && tip.title == "octocat-docs: unused in 4 sessions")
    }

    @Test func collidingServerNamesGiveOneTip() throws {
        var signals = ProjectSignals(project: shop)
        signals.claudeXRay = xray(servers: [("octocat.docs", 3_000), ("octocat_docs", 9_000)])
        signals.mcpAdvice = [advice("octocat_docs", tokens: 9_000), advice("octocat.docs", tokens: 3_000)]
        let tips = TipSignals.tips([signals])
        #expect(tips.count == 1 && tips.first?.numbers.first == 9_000)
        signals.mcpAdvice.reverse()
        #expect(TipSignals.tips([signals]) == tips)
    }

    @Test func unusedMCPNameNotInXRayGivesNoTip() {
        var signals = ProjectSignals(project: shop)
        signals.claudeXRay = xray(servers: [("octocat-docs", 12_000)])
        signals.mcpAdvice = [advice("figma")]
        #expect(TipSignals.tips([signals]).isEmpty)
        let keyShaped = "Ab12Cd34Ef56Gh78Ij90Kl12Mn34Op56"
        signals.claudeXRay = xray(servers: [(keyShaped, 12_000)])
        signals.mcpAdvice = [advice(keyShaped)]
        #expect(TipSignals.tips([signals]).isEmpty)
        signals.claudeXRay = nil
        signals.mcpAdvice = [advice("octocat-docs")]
        #expect(TipSignals.tips([signals]).isEmpty)
    }

    @Test func stableOrderAndGoneSignal() {
        var blog = ProjectSignals(project: "/Users/me/blog")
        blog.cold = ColdTally(restarts: 3, tokens: 150_000, longWindow: false)
        var shopSignals = ProjectSignals(project: shop)
        shopSignals.claudeXRay = xray(instructions: [9_000], servers: [("octocat-docs", 12_000)])
        shopSignals.mcpAdvice = [advice("octocat-docs")]
        shopSignals.copilotInstructions = CopilotInstructionSize(bytes: 50_000, files: 1)
        shopSignals.cold = ColdTally(restarts: 3, tokens: 150_000, longWindow: false)
        let one = TipSignals.tips([shopSignals, blog])
        let two = TipSignals.tips([blog, shopSignals])
        #expect(one == two)
        #expect(one.map { "\($0.project) \($0.kind.rawValue) \($0.agent.rawValue)" } == [
            "/Users/me/blog coldCache claude",
            "/Users/me/shop coldCache claude",
            "/Users/me/shop heavyInstructions claude",
            "/Users/me/shop heavyInstructions copilot",
            "/Users/me/shop unusedMCP claude",
        ])
        shopSignals.cold = nil
        #expect(!TipSignals.tips([shopSignals, blog]).contains { $0.project == shop && $0.kind == .coldCache })
    }

    @Test func feedPublishesOnlyOnChange() {
        var signals = ProjectSignals(project: shop)
        signals.cold = ColdTally(restarts: 3, tokens: 150_000, longWindow: false)
        var feed = TipFeed()
        #expect(feed.update(TipSignals.tips([signals]))?.count == 1)
        #expect(feed.update(TipSignals.tips([signals])) == nil)
        signals.cold = nil
        #expect(feed.update(TipSignals.tips([signals])) == [])
        #expect(feed.update([]) == nil)
    }
}
