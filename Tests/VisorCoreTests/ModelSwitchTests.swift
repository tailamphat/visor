import Foundation
import Testing
@testable import VisorCore

@Suite("ModelSwitch")
struct ModelSwitchTests {
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    func board(agent: String = "claude") -> AgentBoard {
        var board = AgentBoard()
        board.apply(HookMessage(event: "UserPromptSubmit", pid: 4242,
                                payload: ["session_id": "s1", "cwd": "/Users/me/src/acme", "prompt": "go"]), now: start)
        return board
    }

    func reply(_ model: String, _ n: Int = 0) -> TokenUsage {
        TokenUsage(model: model, timestamp: start.addingTimeInterval(Double(n)), input: 100, output: 50)
    }

    func cost(_ board: inout AgentBoard, _ model: String, _ n: Int = 0) {
        board.setCost(SessionCost(dollars: 0.01, tokens: 150, unpriced: false), lastReply: reply(model, n), session: "s1")
    }

    func session(_ board: AgentBoard) -> AgentSession? { board.sessions.first { $0.id == "s1" } }

    func restore(_ board: AgentBoard) throws -> AgentBoard {
        AgentBoard.restored(from: try board.saved(), isAlive: { _ in true })
    }

    @Test func firstModelIsTheBaseline() {
        var b = board()
        cost(&b, "claude-opus-4-5")
        #expect(session(b)?.model == "opus")
        #expect(session(b)?.previousModel == nil)
        expectTrue(!b.takeModelPeek(id: "s1"))
    }

    @Test func changePeeksOnce() {
        var b = board()
        cost(&b, "claude-opus-4-5")
        cost(&b, "claude-sonnet-4-5", 1)
        #expect(session(b)?.model == "sonnet")
        #expect(session(b)?.previousModel == "opus")
        expectTrue(b.takeModelPeek(id: "s1"))
        expectTrue(!b.takeModelPeek(id: "s1"))
        cost(&b, "claude-sonnet-4-5", 2)
        expectTrue(!b.takeModelPeek(id: "s1"))
    }

    @Test func backAndForthPeeksTwice() {
        var b = board()
        cost(&b, "claude-opus-4-5")
        cost(&b, "claude-sonnet-4-5", 1)
        expectTrue(b.takeModelPeek(id: "s1"))
        cost(&b, "claude-opus-4-5", 2)
        #expect(session(b)?.previousModel == "sonnet")
        expectTrue(b.takeModelPeek(id: "s1"))
    }

    @Test func syntheticIsSkipped() {
        var b = board()
        cost(&b, "claude-opus-4-5")
        cost(&b, "<synthetic>", 1)
        #expect(session(b)?.model == "opus")
        cost(&b, "claude-opus-4-5", 2)
        expectTrue(!b.takeModelPeek(id: "s1"))
        #expect(session(b)?.previousModel == nil)
    }

    @Test func sameFamilyIsNoChange() {
        var b = board()
        cost(&b, "claude-opus-4-1")
        cost(&b, "CLAUDE-OPUS-4.5", 1)
        expectTrue(!b.takeModelPeek(id: "s1"))
    }

    @Test func sameModelDoesNotRepublish() {
        var a = board()
        cost(&a, "claude-opus-4-5")
        var b = a
        cost(&b, "claude-opus-4-5", 5)
        #expect(!b.differsVisibly(from: a))
    }

    @Test func modelChangeRepublishes() {
        var a = board()
        cost(&a, "claude-opus-4-5")
        var b = a
        cost(&b, "claude-sonnet-4-5", 5)
        #expect(b.differsVisibly(from: a))
    }

    @Test func oldSavedSessionsLoad() throws {
        let json = #"[{"id":"s1","pid":4242,"cwd":"/Users/me/src/acme","state":{"done":{}},"since":0,"lastEvent":0,"agent":"Claude Code","askedForReply":false}]"#
        var b = AgentBoard.restored(from: Data(json.utf8), isAlive: { _ in true })
        #expect(session(b)?.model == nil)
        expectTrue(!b.takeModelPeek(id: "s1"))
        cost(&b, "claude-opus-4-5")
        #expect(session(b)?.model == "opus")
        expectTrue(!b.takeModelPeek(id: "s1"))
    }

    @Test func takenPeekSurvivesRestart() throws {
        var b = board()
        cost(&b, "claude-opus-4-5")
        cost(&b, "claude-sonnet-4-5", 1)
        expectTrue(b.takeModelPeek(id: "s1"))
        var again = try restore(b)
        expectTrue(!again.takeModelPeek(id: "s1"))

        var pending = board()
        cost(&pending, "claude-opus-4-5")
        cost(&pending, "claude-sonnet-4-5", 1)
        var restored = try restore(pending)
        expectTrue(restored.takeModelPeek(id: "s1"))
        expectTrue(!restored.takeModelPeek(id: "s1"))
    }

    @Test func restoredFirstReadIsBaseline() throws {
        var b = board()
        cost(&b, "claude-opus-4-5")
        var r = try restore(b)
        cost(&r, "claude-sonnet-4-5", 1)
        #expect(session(r)?.model == "sonnet")
        expectTrue(!r.takeModelPeek(id: "s1"))
        cost(&r, "claude-haiku-4-5", 2)
        expectTrue(r.takeModelPeek(id: "s1"))

        var same = try restore(b)
        cost(&same, "claude-opus-4-5", 1)
        expectTrue(!same.takeModelPeek(id: "s1"))
        cost(&same, "claude-sonnet-4-5", 2)
        expectTrue(same.takeModelPeek(id: "s1"))

        // A pending switch whose first read after a restore differs: never shown, nothing left over.
        var pending = board()
        cost(&pending, "claude-opus-4-5")
        cost(&pending, "claude-sonnet-4-5", 1)
        var moved = try restore(pending)
        cost(&moved, "claude-haiku-4-5", 2)
        expectTrue(!moved.takeModelPeek(id: "s1"))
        #expect(session(moved)?.previousModel == nil)
        #expect(session(moved)?.model == "haiku")
    }

    /// Only agents that expose a model take one (epic QA E5c, E5d): `_model` on Copilot or
    /// Antigravity shows no pill and no peek.
    @Test func onlyAgentsWithAModel() {
        for (provider, takes) in [("copilot", false), ("antigravity", false), ("codex", true), ("claude", true)] {
            var b = AgentBoard()
            var m = HookMessage(event: "UserPromptSubmit", pid: 4242,
                                payload: ["session_id": "s1", "cwd": "/Users/me/src/acme", "prompt": "go"])
            m.provider = provider
            b.apply(m, now: start)
            b.setModel("claude-opus-4-5", session: "s1")
            b.setModel("claude-sonnet-4-5", session: "s1")
            cost(&b, "claude-haiku-4-5", 3)
            #expect((session(b)?.model != nil) == takes, "\(provider)")
            #expect(b.takeModelPeek(id: "s1") == takes, "\(provider)")
        }
        var s = AgentSession(id: "a1", agent: "Antigravity", cwd: "/Users/me/src/acme", state: .done)
        s.noteModel("gpt-5")
        #expect(s.model == nil)
    }

    @Test func setModelWorksForAnyAgent() {
        var b = board()
        b.setModel("gpt-5", session: "s1")
        expectTrue(!b.takeModelPeek(id: "s1"))
        b.setModel("gpt-5-codex", session: "s1")
        #expect(session(b)?.model == "gpt-5 codex")
        expectTrue(b.takeModelPeek(id: "s1"))
    }

    @Test func noModelMeansNoLabel() {
        var b = board()
        #expect(session(b)?.model == nil)
        b.setCost(SessionCost(dollars: 0.01, tokens: 150, unpriced: false), lastReply: nil, session: "s1")
        #expect(session(b)?.model == nil)
        cost(&b, "claude-opus-4-5")
        b.setCost(SessionCost(dollars: 0.02, tokens: 300, unpriced: false), lastReply: nil, session: "s1")
        #expect(session(b)?.model == "opus")
        expectTrue(!b.takeModelPeek(id: "s1"))
    }

    /// The label a session card shows rides along when another agent's session is synced.
    @Test func noteModelOnASessionValue() {
        var s = AgentSession(id: "c1", agent: "Codex CLI", cwd: "/Users/me/src/acme", state: .done)
        s.noteModel("gpt-5")
        s.noteModel("o3")
        #expect(s.model == "o3" && s.previousModel == "gpt-5")
    }
}
