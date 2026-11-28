import Foundation
import Testing
@testable import VisorCore

@Suite("Tip sources")
struct TipSourcesTests {
    let calendar = tipCalendar("Asia/Ho_Chi_Minh")
    var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 10))! }
    let shop = "/Users/me/web-shop"
    let octo = "/Users/me/octocat"

    func xray(total: Int = 30_000, instructions: Int = 0, skills: [XRaySkill]? = nil) -> HarnessXRay {
        HarnessXRay(total: total, model: "claude-opus-4-5", prompt: 0, skills: 0,
                    instructions: instructions > 0 ? [XRayFile(path: "/Users/me/web-shop/CLAUDE.md", tokens: instructions)] : [],
                    mcp: [XRayServer(name: "figma", tokens: 3_000, tools: 9), XRayServer(name: "linear", tokens: 2_000, tools: 5)],
                    systemAndTools: total, skillList: skills)
    }
    func replies(_ count: Int, base: Int = 0) -> [String: [ColdReply]] {
        [TipDay.key(now, calendar: calendar): (0..<count).map { ColdReply(id: base + $0, tokens: 60_000, at: now, longWindow: false) }]
    }

    @Test func signalsOnlyForLiveProjects() {
        var ledger = ColdRestartLedger()
        ledger.record(session: "old", project: "/Users/me/old", replies: replies(3), now: now, calendar: calendar)
        let sessions = [TipSession(id: "s1", agent: .claude, cwd: shop, xray: xray())]
        let projects = TipSources.projects(sessions: sessions, ledger: ledger, copilot: [:], advice: [:], now: now, calendar: calendar)
        #expect(projects.map(\.project) == [shop])
        #expect(projects.first?.cold == nil)
    }

    @Test func coldFromLedgerKeepsEndedSession() {
        var ledger = ColdRestartLedger()
        ledger.record(session: "ended", project: shop, replies: replies(2), now: now, calendar: calendar)
        ledger.record(session: "live", project: shop, replies: replies(1, base: 10), now: now, calendar: calendar)
        let sessions = [TipSession(id: "live", agent: .claude, cwd: shop, xray: nil)]
        let projects = TipSources.projects(sessions: sessions, ledger: ledger, copilot: [:], advice: [:], now: now, calendar: calendar)
        #expect(projects.first?.cold?.restarts == 3)
        #expect(TipSignals.tips(projects).map(\.kind) == [.coldCache])
    }

    @Test func biggestClaudeXRayAndCopilotSizePerProject() {
        let sessions = [TipSession(id: "a", agent: .claude, cwd: shop, xray: xray(total: 20_000, instructions: 9_000)),
                        TipSession(id: "b", agent: .claude, cwd: shop, xray: xray(total: 40_000, instructions: 12_000)),
                        TipSession(id: "c", agent: .copilot, cwd: octo, xray: nil)]
        let copilot = [octo: CopilotInstructionSize(bytes: 40_000, files: 2)]
        let projects = TipSources.projects(sessions: sessions, ledger: ColdRestartLedger(), copilot: copilot, advice: [:], now: now, calendar: calendar)
        #expect(projects.map(\.project) == [octo, shop])
        #expect(projects.last?.claudeXRay?.instructionTokens == 12_000)
        #expect(projects.first?.copilotInstructions?.bytes == 40_000)
    }

    @Test func adviceMergedPerProjectByServer() {
        let sessions = [TipSession(id: "a", agent: .claude, cwd: shop, xray: xray()),
                        TipSession(id: "b", agent: .claude, cwd: shop, xray: xray())]
        let figma = MCPAdvice(server: "figma", tokens: 3_000, notCalled: 4, sessions: 5, project: "web-shop")
        let linear = MCPAdvice(server: "linear", tokens: 2_000, notCalled: 5, sessions: 5, project: "web-shop")
        let projects = TipSources.projects(sessions: sessions, ledger: ColdRestartLedger(), copilot: [:],
                                           advice: ["a": [figma], "b": [figma, linear]], now: now, calendar: calendar)
        #expect(projects.first?.mcpAdvice.map(\.server).sorted() == ["figma", "linear"])
        #expect(TipSignals.tips(projects).compactMap(\.subject).sorted() == ["figma", "linear"])
    }

    @Test func answeredServerDropsItsTip() {
        let figma = MCPAdvice(server: "figma", tokens: 3_000, notCalled: 4, sessions: 5, project: "web-shop")
        let linear = MCPAdvice(server: "linear", tokens: 2_000, notCalled: 5, sessions: 5, project: "web-shop")
        #expect(TipSources.dropAnswered([figma, linear], tool: "mcp__figma__get_file").map(\.server) == ["linear"])
        #expect(TipSources.dropAnswered([figma, linear], tool: "Bash").count == 2)
    }

    @Test func skillSourcePicksBiggestXRayOrSelected() {
        let list = [XRaySkill(name: "deploy", tokens: 40, described: true, lead: nil, measured: true)]
        let sessions = [TipSession(id: "a", agent: .claude, cwd: shop, xray: xray(total: 20_000, skills: list)),
                        TipSession(id: "b", agent: .claude, cwd: octo, xray: xray(total: 40_000, skills: list)),
                        TipSession(id: "c", agent: .claude, cwd: "/Users/me/none", xray: xray(total: 90_000))]
        #expect(TipSources.skillSource(sessions: sessions, selected: nil)?.project == octo)
        #expect(TipSources.skillSource(sessions: sessions, selected: "a")?.project == shop)
        #expect(TipSources.skillSource(sessions: sessions, selected: "gone")?.project == octo)
        #expect(TipSources.skillSource(sessions: [], selected: nil) == nil)
    }

    @Test func copilotMeasuresOnlyNewSessionOrCwd() {
        var watch = CopilotWatch()
        let one = [TipSession(id: "c1", agent: .copilot, cwd: octo, xray: nil),
                   TipSession(id: "k1", agent: .claude, cwd: shop, xray: nil)]
        #expect(watch.changes(one).measure == [octo])
        #expect(watch.changes(one).measure.isEmpty)
        let moved = [TipSession(id: "c1", agent: .copilot, cwd: shop, xray: nil)]
        #expect(watch.changes(moved).measure == [shop])
        let another = moved + [TipSession(id: "c2", agent: .copilot, cwd: shop, xray: nil)]
        #expect(watch.changes(another).measure == [shop])
    }

    @Test func copilotCacheDropsGoneProjects() {
        var watch = CopilotWatch()
        _ = watch.changes([TipSession(id: "c1", agent: .copilot, cwd: octo, xray: nil)])
        let change = watch.changes([TipSession(id: "c2", agent: .copilot, cwd: shop, xray: nil)])
        #expect(change.measure == [shop])
        #expect(change.drop == [octo])
        #expect(watch.changes([]).drop == [shop])
    }

    @Test func skillsFromSessionsWithAListIgnoreOthers() {
        let list = [XRaySkill(name: "deploy", tokens: 40, described: true, lead: nil, measured: true)]
        let keyed = "/Users/me/" + FakeSkillKeys.github
        let sessions = [TipSession(id: "a", agent: .claude, cwd: shop, xray: xray(total: 20_000, skills: list)),
                        TipSession(id: "b", agent: .claude, cwd: shop, xray: xray(total: 90_000, skills: [])),
                        TipSession(id: "c", agent: .claude, cwd: octo, xray: xray(total: 99_000)),
                        TipSession(id: "d", agent: .claude, cwd: keyed, xray: xray(total: 95_000, skills: list))]
        #expect(TipSources.skillSource(sessions: sessions, selected: nil)?.session == "a")
        #expect(TipSources.skillSource(sessions: sessions, selected: "b")?.session == "a")
        #expect(TipSources.skillSource(sessions: sessions, selected: "d")?.session == "a")
        #expect(TipSources.skillSources(sessions: sessions).map(\.project) == [shop])
    }

    @Test func skillTipsFromEveryProjectWithAList() {
        let one = [XRaySkill(name: "deploy", tokens: 40, described: false, lead: nil, measured: true)]
        let sessions = [TipSession(id: "a", agent: .claude, cwd: shop, xray: xray(total: 20_000, skills: one)),
                        TipSession(id: "b", agent: .claude, cwd: octo, xray: xray(total: 40_000, skills: one)),
                        TipSession(id: "c", agent: .claude, cwd: octo, xray: xray(total: 10_000, skills: one))]
        #expect(TipSources.skillSources(sessions: sessions).map(\.session) == ["b", "a"])
    }

    @Test func slashRunAndSkillHookCountOnce() {
        var runs = SkillRunDedupe()
        let t = Date(timeIntervalSince1970: 1_000_000)
        let r1 = runs.admit(session: "s1", skill: "deploy", at: t, from: .hook)
        #expect(r1)
        let r2 = runs.admit(session: "s1", skill: "deploy", at: t.addingTimeInterval(-3), from: .slash)
        #expect(!r2)
        let r3 = runs.admit(session: "s1", skill: "deploy", at: t.addingTimeInterval(60), from: .slash)
        #expect(r3)
        let r4 = runs.admit(session: "s1", skill: "acme:deploy", at: t.addingTimeInterval(62), from: .hook)
        #expect(!r4)
        let r5 = runs.admit(session: "s2", skill: "deploy", at: t, from: .slash)
        #expect(r5)
        let r6 = runs.admit(session: "s1", skill: "deploy", at: t.addingTimeInterval(120), from: .hook)
        #expect(r6)
        let r7 = runs.admit(session: "s1", skill: "deploy", at: t.addingTimeInterval(121), from: .hook)
        #expect(r7)
        runs.forget(session: "s1")
        let r8 = runs.admit(session: "s1", skill: "deploy", at: t.addingTimeInterval(122), from: .slash)
        #expect(r8)
    }
}
