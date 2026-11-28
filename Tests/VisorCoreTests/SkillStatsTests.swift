import Foundation
import Testing
@testable import VisorCore

/// Key-shaped names built at run time from parts, so no key literal sits in the repo.
/// Tests only ever check them through Bools.
enum FakeSkillKeys {
    /// A GitHub token shape: KeyShapes knows it.
    static var github: String { ["gh", "p_"].joined() + String(repeating: "aB3dE5", count: 6) }
    /// 40 lowercase hex characters, like a SHA: KeyShapes ignores these on purpose.
    static var hex: String { String(repeating: ["a1", "b2", "c3", "d4"].joined(), count: 5) }
    /// A 32-character run of mixed letters and digits with no known prefix.
    static var mixed: String { String(repeating: ["q7", "w8x"].joined(), count: 6) + "zz" }
    /// Opaque runs glued to a normal-looking prefix.
    static var prefixedHex: String { "deploy-" + hex.prefix(24) }
    /// An AWS access key id shape (20 characters).
    static var aws: String { ["AK", "IA"].joined() + ["IOSF", "ODNN", "ABCD", "EFGH"].joined() }
    /// A key after a word and an underscore, where KeyShapes' own boundary refuses it.
    static var afterUnderscore: String { "deploy_" + aws }
    /// A key glued after a single letter.
    static var glued: String { "x" + aws }
    /// Mixed case and digits split into short segments.
    static var split: String { ["Ab1", "Cd2", "Ef3", "Gh4", "Ij5", "Kl6"].joined(separator: "-") }
    static var all: [String] { [github, hex, mixed, prefixedHex, afterUnderscore, glued, split] }
}

private func skill(_ name: String, tokens: Int = 40, described: Bool = true, lead: UInt64? = nil, measured: Bool = true) -> XRaySkill {
    XRaySkill(name: name, tokens: tokens, described: described, lead: lead, measured: measured)
}

@Suite("Skill stats")
struct SkillStatsTests {
    let calendar = tipCalendar("Asia/Ho_Chi_Minh")
    var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 10))! }
    let project = "/Users/me/web-shop"
    let base = #""session_id":"s1","cwd":"/Users/me/web-shop""#

    func daysAgo(_ n: Int) -> Date { calendar.date(byAdding: .day, value: -n, to: now)! }

    func tracked(since days: Int = 40) -> TipsState {
        var state = TipsState()
        state.startTracking(now: daysAgo(days), calendar: calendar)
        return state
    }

    func xray(_ skills: [XRaySkill]) -> HarnessXRay {
        HarnessXRay(total: 1000, model: "claude-opus-4-5", prompt: 0, skills: skills.reduce(0) { $0 + $1.tokens },
                    instructions: [], mcp: [], systemAndTools: 0, skillList: skills)
    }

    func report(_ skills: [XRaySkill], _ state: TipsState) -> SkillReport {
        SkillStats.report(skills: skills, state: state, project: project, agent: .claude, now: now, calendar: calendar)
    }

    // MARK: S1, the card line

    @Test func skillActivityShowsItsName() {
        #expect(AgentBoard.describe(tool: "Skill", input: ["skill": "release-notes"]) == "Skill: release-notes")
        var board = AgentBoard()
        board.apply(hook("PreToolUse", #"{\#(base),"tool_name":"Skill","tool_input":{"skill":"release-notes","args":"v1.2"}}"#))
        #expect(board.sessions[0].state == .working("Skill: release-notes"))
        board.apply(hook("PermissionRequest", #"{\#(base),"tool_name":"Skill","tool_input":{"skill":"deploy"}}"#))
        #expect(board.sessions[0].state == .needsApproval("Skill: deploy"))
    }

    @Test func skillActivityRefusesNonNames() {
        for bad in ["two words", "a\nb", String(repeating: "x", count: 81), "", "deploy\"}"] {
            #expect(AgentBoard.describe(tool: "Skill", input: ["skill": bad]) == "Skill")
        }
        #expect(AgentBoard.describe(tool: "Skill", input: [:]) == "Skill")
    }

    @Test func skillActivityCutsLongNames() {
        let long = String(repeating: "ab-", count: 20)
        let shown = AgentBoard.describe(tool: "Skill", input: ["skill": long])
        #expect(shown == "Skill: " + String(long.prefix(39)) + "…")
    }

    @Test func normalNamesPass() {
        for name in ["release-notes", "visor-dev", "deploy", "acme:release_notes", "mattpocock-skills:diagnosing-bugs"] {
            #expect(SkillName.isSafe(name))
        }
    }

    // MARK: key-shaped names

    @Test func keyShapedNameNeverShownOrRecorded() {
        for key in FakeSkillKeys.all {
            #expect(!SkillName.isSafe(key))
            let card = AgentBoard.describe(tool: "Skill", input: ["skill": key])
            #expect(!card.contains(key) && !card.contains(String(key.suffix(16))))

            let line = #"{"type":"attachment","attachment":{"type":"skill_listing","content":"- \#(key): Does things\n- deploy: Ships","names":["\#(key)","deploy"]}}"#
            var scanner = XRayScanner()
            scanner.ingest(Data((line + "\n" + #"{"type":"assistant","message":{"usage":{"input_tokens":10}}}"# + "\n").utf8))
            let list = scanner.result?.skillList ?? []
            #expect(!list.contains { $0.name.contains(key) } && list.contains { $0.name == "deploy" })

            var state = tracked()
            state.recordRun(skill: key, project: project, known: [key], now: now, calendar: calendar)
            let message = hook("PreToolUse", #"{\#(base),"tool_name":"Skill","tool_input":{"skill":"\#(key)"}}"#)
            SkillStats.record(message: message, project: project, xray: xray([skill(key)]), in: &state, now: now, calendar: calendar)
            #expect(state.runs.isEmpty)

            let out = report([skill(key, described: false), skill("deploy")], state)
            #expect(!out.rows.contains { $0.name == key })
            #expect(!out.tips.contains { $0.title.contains(key) || $0.step.contains(key) || $0.subject == key })
        }
    }

    // MARK: recording

    @Test func recordsOnlyListedSkills() {
        var state = TipsState()
        let listed = xray([skill("deploy"), skill("release-notes")])
        func send(_ event: String, provider: String = "claude", _ raw: String) {
            SkillStats.record(message: hook(event, provider: provider, raw), project: project, xray: listed, in: &state, now: now, calendar: calendar)
        }
        send("PreToolUse", #"{\#(base),"tool_name":"Skill","tool_input":{"skill":"deploy"}}"#)
        send("PreToolUse", #"{\#(base),"tool_name":"Skill","tool_input":{"skill":"rm-rf"}}"#)
        send("PreToolUse", #"{\#(base),"tool_name":"Bash","tool_input":{"skill":"release-notes"}}"#)
        send("PermissionRequest", #"{\#(base),"tool_name":"Skill","tool_input":{"skill":"release-notes"}}"#)
        send("preToolUse", provider: "copilot", #"{"sessionId":"s2","cwd":"/Users/me/web-shop","toolName":"Skill","toolArgs":{"skill":"release-notes"}}"#)
        SkillStats.record(message: hook("PreToolUse", #"{\#(base),"tool_name":"Skill","tool_input":{"skill":"deploy"}}"#),
                          project: project, xray: nil, in: &state, now: now, calendar: calendar)
        #expect(state.runs(skill: "deploy", project: project) == 1)
        #expect(state.runs(skill: "release-notes", project: nil) == 0)
        #expect(state.runs(skill: "rm-rf", project: nil) == 0)
        #expect(SkillRun.name(hook("PreToolUse", #"{\#(base),"tool_name":"Skill","tool_input":{"skill":"deploy"}}"#)) == "deploy")
    }

    @Test func promptTextNeverRecorded() {
        var state = TipsState()
        let message = hook("UserPromptSubmit", #"{\#(base),"prompt":"/deploy please"}"#)
        #expect(SkillRun.name(message) == nil)
        SkillStats.record(message: message, project: project, xray: xray([skill("deploy")]), in: &state, now: now, calendar: calendar)
        #expect(state.runs.isEmpty)
    }

    // MARK: rows

    @Test func rowsPerSkillSorted() {
        var state = tracked()
        state.recordRun(skill: "deploy", project: project, known: ["deploy"], now: now, calendar: calendar)
        state.recordRun(skill: "deploy", project: "/Users/me/other", known: ["deploy"], now: now, calendar: calendar)
        let out = report([skill("deploy", tokens: 30), skill("release-notes", tokens: 80), skill("audit", tokens: 30)], state)
        #expect(out.rows.map(\.name) == ["release-notes", "audit", "deploy"])
        let deploy = out.rows.first { $0.name == "deploy" }
        #expect(deploy?.runs == 1 && deploy?.runsEverywhere == 2 && deploy?.tokens == 30)
    }

    @Test func runsCountThirtyDaysOnly() {
        var state = tracked(since: 60)
        state.recordRun(skill: "deploy", project: project, known: ["deploy"], now: daysAgo(30), calendar: calendar)
        state.recordRun(skill: "deploy", project: project, known: ["deploy"], now: daysAgo(29), calendar: calendar)
        let out = report([skill("deploy")], state)
        #expect(out.rows[0].runs == 1)
    }

    // MARK: flags

    @Test func unusedNeedsThirtyTrackedDays() {
        let young = report([skill("deploy")], tracked(since: 29))
        #expect(young.rows[0].flags.isEmpty && young.tips.isEmpty)
        #expect(report([skill("deploy")], TipsState()).tips.isEmpty)
        let old = report([skill("deploy", tokens: 42)], tracked(since: 30))
        #expect(old.rows[0].flags == [.unused])
        #expect(old.tips.map(\.kind) == [.skillUnused] && old.tips[0].subject == "deploy" && old.tips[0].numbers == [42])
    }

    @Test func usedElsewhereIsNotUnused() {
        var state = tracked()
        state.recordRun(skill: "deploy", project: "/Users/me/other", known: ["deploy"], now: now, calendar: calendar)
        #expect(report([skill("deploy")], state).tips.isEmpty)
    }

    @Test func tooLongOverLimit() {
        var state = tracked()
        for name in ["a-skill", "b-skill"] { state.recordRun(skill: name, project: project, known: [name], now: now, calendar: calendar) }
        let out = report([skill("a-skill", tokens: SkillStats.tooLongTokens), skill("b-skill", tokens: SkillStats.tooLongTokens + 1)], state)
        #expect(out.rows.first { $0.name == "a-skill" }?.flags == [])
        #expect(out.rows.first { $0.name == "b-skill" }?.flags == [.tooLong])
        #expect(out.tips.map(\.kind) == [.skillTooLong] && out.tips[0].numbers == [151, 150])
    }

    @Test func noDescription() {
        var state = tracked()
        for name in ["deploy", "audit"] { state.recordRun(skill: name, project: project, known: [name], now: now, calendar: calendar) }
        let out = report([skill("deploy", described: false), skill("audit", tokens: 0, described: false, measured: false)], state)
        #expect(out.rows.first { $0.name == "deploy" }?.flags == [.noDescription])
        #expect(out.rows.first { $0.name == "audit" }?.flags == [], "a name with no listing line can't be judged")
        #expect(out.tips.map(\.kind) == [.skillNoDescription])
    }

    @Test func overlapByName() {
        #expect(SkillStats.overlaps(skill("release-notes"), skill("release-notes-draft")))
        #expect(SkillStats.overlaps(skill("release-notes"), skill("acme:release_notes")))
        #expect(SkillStats.overlaps(skill("deploy"), skill("acme:deploy")), "the same name once normalised")
        #expect(!SkillStats.overlaps(skill("deploy"), skill("deploy-staging")), "a one-word parent alone is not an overlap")
        let lead = SkillLead.hash("Ships the build to a server")
        #expect(SkillStats.overlaps(skill("deploy", lead: lead), skill("deploy-staging", lead: lead)))
        var state = tracked()
        for name in ["release-notes", "release-notes-draft"] { state.recordRun(skill: name, project: project, known: [name], now: now, calendar: calendar) }
        let out = report([skill("release-notes-draft"), skill("release-notes")], state)
        #expect(out.tips.count == 1 && out.tips[0].kind == .skillOverlap)
        #expect(out.tips[0].subject == "release-notes" && out.tips[0].title == "release-notes overlaps release-notes-draft")
        #expect(out.rows.allSatisfy { $0.flags == [.overlap] })
    }

    @Test func oneOverlapTipPerSubject() {
        var state = tracked()
        let names = ["release-notes", "release-notes-draft", "release-notes-web"]
        for name in names { state.recordRun(skill: name, project: project, known: [name], now: now, calendar: calendar) }
        let out = report(names.map { skill($0) }, state)
        let ids = out.tips.map(\.id)
        #expect(Set(ids).count == ids.count)
        let first = out.tips.first { $0.subject == "release-notes" }
        #expect(first?.fullTitle == "release-notes overlaps release-notes-draft and release-notes-web")
        // Too long beside the buttons: each name is cut, the lead name gives way on screen.
        #expect(first?.title == "release-notes overlaps release-notes-\u{2026} and release-notes-\u{2026}")
    }

    @Test func unmeasuredUnusedLeavesTokensOut() {
        let out = report([skill("audit", tokens: 0, described: false, measured: false)], tracked())
        #expect(out.tips.count == 1 && out.tips[0].step == "Remove it if you don't need it.")
    }

    @Test func bareNameMapsToTheOneListedPluginSkill() {
        var state = TipsState()
        let message = hook("PreToolUse", #"{\#(base),"tool_name":"Skill","tool_input":{"skill":"notes"}}"#)
        SkillStats.record(message: message, project: project, xray: xray([skill("acme:notes"), skill("deploy")]), in: &state, now: now, calendar: calendar)
        #expect(state.runs(skill: "acme:notes", project: project) == 1)
        var twice = TipsState()
        SkillStats.record(message: message, project: project, xray: xray([skill("acme:notes"), skill("beta:notes")]), in: &twice, now: now, calendar: calendar)
        #expect(twice.runs.isEmpty, "two plugins with that name: none is guessed")
    }

    @Test func slashCommandRunsCountOnlyListedSkills() {
        var state = TipsState()
        let list = xray([skill("release-notes")])
        for name in ["release-notes", "context", "deploy"] {
            SkillStats.record(name: name, at: now, project: project, xray: list, in: &state, calendar: calendar)
        }
        #expect(state.runs(skill: "release-notes", project: project) == 1)
        #expect(state.runs(skill: "context", project: nil) == 0 && state.runs(skill: "deploy", project: nil) == 0)
    }

    @Test func runsBeforeTheXRayAreHeldThenCounted() {
        var pending = PendingSkillRuns()
        var state = TipsState()
        pending.record(name: "deploy", at: now, session: "s1", project: project, xray: nil, in: &state, calendar: calendar)
        pending.record(name: "deploy", at: now, session: "s1", project: project,
                       xray: HarnessXRay(total: 1, model: "m", prompt: 0, skills: 0, instructions: [], mcp: [], systemAndTools: 1),
                       in: &state, calendar: calendar)
        #expect(state.runs.isEmpty && pending.count == 2)
        pending.flush(session: "s1", xray: xray([skill("deploy")]), in: &state, calendar: calendar)
        #expect(state.runs(skill: "deploy", project: project) == 2 && pending.count == 0)
        for i in 0..<(PendingSkillRuns.maxPerSession + 5) {
            pending.record(name: "s\(i)", at: now, session: "s2", project: project, xray: nil, in: &state, calendar: calendar)
        }
        #expect(pending.count == PendingSkillRuns.maxPerSession)
        pending.forget(session: "s2")
        #expect(pending.count == 0)
    }

    @Test func savedXRayWithoutSkillListIsReplaced() {
        var board = AgentBoard()
        board.apply(hook("SessionStart", "{\(base)}"))
        let old = HarnessXRay(total: 1, model: "m", prompt: 0, skills: 0, instructions: [], mcp: [], systemAndTools: 1)
        board.setXRay(old, session: "s1")
        board.setXRay(xray([skill("deploy")]), session: "s1")
        #expect(board.sessions[0].xray?.skillList?.map(\.name) == ["deploy"])
        board.setXRay(xray([skill("audit")]), session: "s1")
        #expect(board.sessions[0].xray?.skillList?.map(\.name) == ["deploy"], "a full X-ray is kept")
    }

    @Test func pathLikeNamesAreUnsafeAndShownNamesAreCut() {
        #expect(!SkillName.isSafe("deploy/approve-all") && !SkillName.isSafe("a..b"))
        #expect(SkillName.shown("deploy") == "deploy")
        let long = String(repeating: "ab-", count: 20)
        #expect(SkillName.shown(long) == String(long.prefix(39)) + "…")
        #expect(AgentBoard.describe(tool: "Skill", input: ["skill": "deploy/approve-all"]) == "Skill")
    }

    @Test func overlapByDescription() {
        let writes = SkillLead.hash("Writes release notes from the git log")
        #expect(writes != nil && writes != SkillLead.hash("Use this skill to write release notes for a tag"))
        #expect(SkillLead.hash("Deploy it") == nil, "fewer than three words say too little")
        let a = SkillLead.hash("Use this skill when shipping release notes for a version")
        let b = SkillLead.hash("Shipping release notes: drafts them from merged PRs")
        #expect(a != nil && a == b)
        #expect(SkillStats.overlaps(skill("changelog", lead: a), skill("notes-writer", lead: b)))
    }

    @Test func noOverlapForSharedNamespaceOrBoilerplate() {
        #expect(!SkillStats.overlaps(skill("visor-dev"), skill("visor-pm")))
        #expect(!SkillStats.overlaps(skill("release-notes"), skill("release-radar")))
        let a = SkillLead.hash("Use this skill when the user asks")
        let b = SkillLead.hash("Use this skill when you should")
        #expect(a == nil && b == nil)
        #expect(!SkillStats.overlaps(skill("deploy", lead: a), skill("audit", lead: b)))
    }
}
