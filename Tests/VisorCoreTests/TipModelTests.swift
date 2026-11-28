import Foundation
import Testing
@testable import VisorCore

/// Names a test session discovered (the allowlist I2/I3 pass from skill and MCP lists).
let tipKnown: Set<String> = ["github", "linear", "deploy", "deploy-prod", "ship", "s", "s0", "s1", "s2",
                             "plugin:deploy-prod_2.v1"]

@Suite("Tip model")
struct TipModelTests {
    let project = "/Users/me/octocat"

    @Test func idIsStablePerProjectKindAndSubject() throws {
        let a = try #require(Tip.unusedMCP(agent: .claude, project: project, server: "github", tokens: 9_400, sessions: 5, known: tipKnown))
        let b = try #require(Tip.unusedMCP(agent: .claude, project: project, server: "github", tokens: 12_000, sessions: 7, known: tipKnown))
        let other = try #require(Tip.unusedMCP(agent: .claude, project: project, server: "linear", tokens: 9_400, sessions: 5, known: tipKnown))
        let elsewhere = try #require(Tip.unusedMCP(agent: .claude, project: "/Users/me/hello", server: "github", tokens: 9_400, sessions: 5, known: tipKnown))
        #expect(a.id == b.id)
        #expect(a.id != other.id)
        #expect(a.id != elsewhere.id)
        #expect(a.id == "unusedMCP|/Users/me/octocat|github")
        #expect(Tip.coldCache(agent: .claude, project: project, restarts: 2, rewrittenTokens: 50_000, windowMinutes: 5)?.id
                == "coldCache|/Users/me/octocat|")
        #expect(a.group == "/Users/me/octocat|unusedMCP")
    }

    @Test func coldCacheWording() throws {
        let tip = try #require(Tip.coldCache(agent: .claude, project: project, restarts: 3, rewrittenTokens: 62_000, windowMinutes: 5))
        #expect(tip.kind == .coldCache && tip.numbers == [3, 62_000, 5] && tip.subject == nil)
        #expect(tip.title == "Cache went cold 3 times today")
        #expect(tip.step == "Each restart rewrote 62k tokens. Replies more than 5 min apart start cold.")
        let once = try #require(Tip.coldCache(agent: .claude, project: project, restarts: 1, rewrittenTokens: 900, windowMinutes: 60))
        #expect(once.title == "Cache went cold once today")
        #expect(once.step == "Each restart rewrote 900 tokens. Replies more than 60 min apart start cold.")
    }

    @Test func heavyInstructionsWording() throws {
        let tip = try #require(Tip.heavyInstructions(agent: .copilot, project: project, tokens: 18_000, files: 2))
        #expect(tip.agent == .copilot && tip.numbers == [18_000, 2])
        #expect(tip.title == "Instructions load 18k tokens every session")
        #expect(tip.step == "Move rarely used parts of these 2 files into skills or linked docs.")
        #expect(Tip.heavyInstructions(agent: .claude, project: project, tokens: 18_000, files: 1)?.step
                == "Move rarely used parts of this file into skills or linked docs.")
    }

    @Test func unusedMCPWording() throws {
        let tip = try #require(Tip.unusedMCP(agent: .claude, project: project, server: "github", tokens: 9_400, sessions: 5, known: tipKnown))
        #expect(tip.subject == "github" && tip.numbers == [9_400, 5])
        #expect(tip.title == "github: unused in 5 sessions")
        #expect(tip.step == "Its tools add 9k tokens to each session. Turn it off for this project if you don't need it.")
    }

    @Test func skillUnusedWording() throws {
        let tip = try #require(Tip.skillUnused(agent: .claude, project: project, skill: "deploy", tokens: 120, known: tipKnown))
        #expect(tip.title == "deploy: no runs in 30 days")
        #expect(tip.step == "Its listing adds 120 tokens to each session. Remove it if you don't need it.")
    }

    @Test func skillOverlapWording() throws {
        let tip = try #require(Tip.skillOverlap(agent: .claude, project: project, skill: "deploy", other: "deploy-prod", known: tipKnown))
        #expect(tip.subject == "deploy" && tip.numbers == [])
        #expect(tip.title == "deploy overlaps deploy-prod")
        #expect(tip.step == "Similar names or descriptions make the agent pick the wrong one. Merge them or make each description distinct.")
    }

    @Test func skillUnusedWithoutTokens() throws {
        let tip = try #require(Tip.skillUnused(agent: .claude, project: project, skill: "deploy", tokens: nil, known: tipKnown))
        #expect(tip.numbers == [] && tip.step == "Remove it if you don't need it.")
    }

    @Test func skillOverlapNamesEveryOther() throws {
        let two = try #require(Tip.skillOverlap(agent: .claude, project: project, skill: "deploy", others: ["deploy-prod", "ship"], known: tipKnown))
        #expect(two.title == "deploy overlaps deploy-prod and ship" && two.numbers == [2])
        let three = try #require(Tip.skillOverlap(agent: .claude, project: project, skill: "deploy", others: ["deploy-prod", "ship", "s"], known: tipKnown))
        #expect(three.title == "deploy overlaps deploy-prod and 2 more")
        #expect(Tip.skillOverlap(agent: .claude, project: project, skill: "deploy", others: [], known: tipKnown) == nil)
    }

    @Test func skillTooLongWording() throws {
        let tip = try #require(Tip.skillTooLong(agent: .claude, project: project, skill: "deploy", tokens: 640, limit: 250, known: tipKnown))
        #expect(tip.numbers == [640, 250])
        #expect(tip.title == "deploy: description is 640 tokens")
        #expect(tip.step == "Descriptions over 250 tokens cost every session. Keep it to one or two lines.")
    }

    @Test func skillNoDescriptionWording() throws {
        let tip = try #require(Tip.skillNoDescription(agent: .claude, project: project, skill: "deploy", known: tipKnown))
        #expect(tip.title == "deploy: no description")
        #expect(tip.step == "Without one the agent can't tell when to use it. Add a one-line description.")
    }

    @Test func wordingHasNoEmDashes() {
        let tips = [
            Tip.coldCache(agent: .claude, project: project, restarts: 3, rewrittenTokens: 62_000, windowMinutes: 5),
            Tip.heavyInstructions(agent: .claude, project: project, tokens: 18_000, files: 2),
            Tip.unusedMCP(agent: .claude, project: project, server: "github", tokens: 9_400, sessions: 5, known: tipKnown),
            Tip.skillUnused(agent: .claude, project: project, skill: "deploy", tokens: 120, known: tipKnown),
            Tip.skillOverlap(agent: .claude, project: project, skill: "deploy", other: "ship", known: tipKnown),
            Tip.skillTooLong(agent: .claude, project: project, skill: "deploy", tokens: 640, limit: 250, known: tipKnown),
            Tip.skillNoDescription(agent: .claude, project: project, skill: "deploy", known: tipKnown),
        ].compactMap { $0 }
        #expect(Set(tips.map(\.kind)) == Set(TipKind.allCases))
        for tip in tips { #expect(!(tip.title + tip.step).contains("\u{2014}")) }
    }

    @Test func buildersRefuseNamesTheRulesRefuse() {
        #expect(Tip.unusedMCP(agent: .claude, project: project, server: "drop the table", tokens: 1, sessions: 1,
                              known: ["drop the table"]) == nil)
        #expect(Tip.skillUnused(agent: .claude, project: project, skill: "notListed", tokens: 1, known: tipKnown) == nil)
        #expect(Tip.skillOverlap(agent: .claude, project: project, skill: "deploy", other: "a\nb", known: tipKnown.union(["a\nb"])) == nil)
        #expect(Tip.coldCache(agent: .claude, project: "relative/path", restarts: 1, rewrittenTokens: 1, windowMinutes: 5) == nil)
        #expect(Tip.heavyInstructions(agent: .claude, project: "/Users/me/a\u{7}b", tokens: 1, files: 1) == nil)
    }

    @Test func keyShapedNamesAreRefused() {
        // Built from parts at run time: never a literal key in the repo.
        let shaped = ["ghp", "_", String(repeating: "aB3", count: 12)].joined()
        let accepted = TipKey.isName(shaped)
        #expect(!accepted)
        let tipMade = Tip.skillUnused(agent: .claude, project: project, skill: shaped, tokens: 1, known: [shaped]) != nil
        #expect(!tipMade)
        #expect(TipKey.isName("plugin:deploy-prod_2.v1"))
        #expect(TipKey.isName("superpowers:brainstorming-and-planning"))
    }
}
