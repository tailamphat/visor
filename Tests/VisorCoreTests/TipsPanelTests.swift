import Foundation
import Testing
@testable import VisorCore

@Suite("Tips panel")
struct TipsPanelTests {
    let calendar = tipCalendar("Asia/Ho_Chi_Minh")
    var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 10))! }
    let shop = "/Users/me/web-shop"
    let octo = "/Users/me/octocat"

    func cold(_ project: String) -> Tip {
        Tip.coldCache(agent: .claude, project: project, restarts: 3, rewrittenTokens: 62_000, windowMinutes: 5)!
    }
    func heavy(_ project: String, agent: TipAgent = .claude) -> Tip {
        Tip.heavyInstructions(agent: agent, project: project, tokens: 11_000, files: 3)!
    }
    func unused(_ skill: String, _ project: String) -> Tip {
        Tip.skillUnused(agent: .claude, project: project, skill: skill, tokens: 560, known: [skill])!
    }
    func row(_ name: String, runs: Int = 0, everywhere: Int = 0, tokens: Int = 100, flags: [SkillFlag] = []) -> SkillRow {
        SkillRow(name: name, runs: runs, runsEverywhere: everywhere, tokens: tokens, flags: flags)
    }

    @Test func lineCountMatchesTheList() throws {
        var state = TipsState()
        let tips = [cold(shop), unused("a", shop), unused("b", shop)]
        let panel = try #require(TipsPanel.make(tips: tips, state: state, skills: nil, now: now, calendar: calendar))
        #expect(panel.count == 3)
        #expect(panel.lineSuffix == "3 tips")
        // Seen marks (I1 data) no longer change the line: it always says what the list holds.
        TipRules.markSeen(tips, in: &state, now: now, calendar: calendar)
        let seen = try #require(TipsPanel.make(tips: tips, state: state, skills: nil, now: now, calendar: calendar))
        #expect(seen.lineSuffix == "3 tips")
        TipRules.gotIt(tips[0], in: &state, now: now)
        let after = try #require(TipsPanel.make(tips: tips, state: state, skills: nil, now: now, calendar: calendar))
        #expect(after.lineSuffix == "2 tips")
    }

    @Test func singularTip() throws {
        let panel = try #require(TipsPanel.make(tips: [cold(shop)], state: TipsState(), skills: nil, now: now, calendar: calendar))
        #expect(panel.lineSuffix == "1 tip")
    }

    @Test func noTipsNoSkillsIsNil() {
        #expect(TipsPanel.make(tips: [], state: TipsState(), skills: nil, now: now, calendar: calendar) == nil)
    }

    @Test func moreExpandsAndFolds() throws {
        let tips = ["a", "b", "c", "d", "e", "f", "g"].map { unused($0, shop) }
        let panel = try #require(TipsPanel.make(tips: tips, state: TipsState(), skills: nil, now: now, calendar: calendar))
        #expect(panel.shown(expanded: false).count == 5)
        #expect(panel.more == 2)
        #expect(panel.shown(expanded: true).count == 7)
        #expect(panel.lineSuffix == "7 tips")
        let folded = panel.tipsHeight(expanded: false)
        let open = panel.tipsHeight(expanded: true)
        // Expanded: the two rows come in and "+2 more" becomes "Show fewer" (same height).
        #expect(open - folded == panel.rows[5].height + panel.rows[6].height)
    }

    @Test func listCapsAtFiveWithMore() throws {
        var state = TipsState()
        let names = ["a", "b", "c", "d", "e", "f", "g"]
        let tips = names.map { unused($0, shop) } + [cold(shop)]
        TipRules.gotIt(tips[0], in: &state, now: now)
        TipRules.turnOff(.coldCache, in: &state)
        let panel = try #require(TipsPanel.make(tips: tips, state: state, skills: nil, now: now, calendar: calendar))
        #expect(panel.shown(expanded: false).count == TipsPanel.maxTips)
        #expect(panel.more == 1)
        #expect(panel.rows.count == 6)
        #expect(panel.rows.first?.tip.subject == "b")
    }

    @Test func rowNamesProjectAndAgent() throws {
        let panel = try #require(TipsPanel.make(tips: [cold(shop), heavy(octo, agent: .copilot)], state: TipsState(),
                                                skills: nil, now: now, calendar: calendar))
        #expect(panel.rows.map(\.project) == ["web-shop", "octocat"])
        let long = Tip.coldCache(agent: .claude, project: "/Users/me/web-shop-experiments-2026", restarts: 3,
                                 rewrittenTokens: 62_000, windowMinutes: 5)!
        let cut = try #require(TipsPanel.make(tips: [long], state: TipsState(), skills: nil, now: now, calendar: calendar))
        #expect(cut.rows.first?.project == "web-shop-experi…")
        #expect(panel.rows.map(\.agentName) == ["Claude Code", "Copilot CLI"])
    }

    @Test func gotItAndOffRepublish() throws {
        var state = TipsState()
        let tips = [cold(shop), cold(octo), heavy(shop)]
        let before = try #require(TipsPanel.make(tips: tips, state: state, skills: nil, now: now, calendar: calendar))
        TipRules.gotIt(heavy(shop), in: &state, now: now)
        let afterGotIt = try #require(TipsPanel.make(tips: tips, state: state, skills: nil, now: now, calendar: calendar))
        #expect(afterGotIt != before)
        #expect(afterGotIt.rows.map(\.tip.kind) == [.coldCache, .coldCache])
        TipRules.turnOff(.coldCache, in: &state)
        #expect(TipsPanel.make(tips: tips, state: state, skills: nil, now: now, calendar: calendar) == nil)
    }

    @Test func skillTipsListed() throws {
        let skills = [XRaySkill(name: "pdf-tools", tokens: 120, described: true, lead: nil, measured: true)]
        var state = TipsState()
        state.startTracking(now: calendar.date(byAdding: .day, value: -40, to: now)!, calendar: calendar)
        let report = SkillStats.report(skills: skills, state: state, project: shop, agent: .claude, now: now, calendar: calendar)
        let section = SkillSection.make(project: shop, report: report)
        let panel = try #require(TipsPanel.make(tips: [cold(shop)] + report.tips, state: state, skills: section,
                                                now: now, calendar: calendar))
        #expect(panel.rows.map(\.tip.kind) == [.coldCache, .skillUnused])
        #expect(panel.rows.last?.tip.subject == "pdf-tools")
    }

    @Test func skillRowLabels() {
        #expect(SkillSection.label(row("a", flags: [.unused])) == SkillLabel(text: "unused 30d", flagged: true))
        #expect(SkillSection.label(row("a", flags: [.overlap])) == SkillLabel(text: "overlaps", flagged: true))
        #expect(SkillSection.label(row("a", flags: [.tooLong])) == SkillLabel(text: "too long", flagged: true))
        #expect(SkillSection.label(row("a", flags: [.noDescription])) == SkillLabel(text: "no description", flagged: true))
        #expect(SkillSection.label(row("a", runs: 14, everywhere: 20)) == SkillLabel(text: "14 runs", flagged: false))
        #expect(SkillSection.label(row("a", runs: 1, everywhere: 1)) == SkillLabel(text: "1 run", flagged: false))
        #expect(SkillSection.help(row("a", runs: 14, everywhere: 20, tokens: 310))
                == "a: about 310 tokens listed every session\n14 here, 20 everywhere in 30 days")
    }

    @Test func skillSectionCapsAndScales() throws {
        let rows = (1...8).map { row("s\($0)", tokens: 900 - $0 * 100) }
        let section = try #require(SkillSection.make(project: shop, report: SkillReport(rows: rows, tips: [])))
        #expect(section.projectName == "web-shop")
        #expect(section.count == 8)
        #expect(section.rows.count == SkillSection.maxRows)
        #expect(section.more == 2)
        #expect(section.rows.first?.scale == 1)
        #expect(SkillSection.make(project: shop, report: SkillReport(rows: [], tips: [])) == nil)
    }

    @Test func heightCountsEveryRow() throws {
        let tips = ["a", "b", "c", "d", "e", "f"].map { unused($0, shop) }
        let rows = (1...7).map { row("s\($0)") }
        let section = SkillSection.make(project: shop, report: SkillReport(rows: rows, tips: []))
        let panel = try #require(TipsPanel.make(tips: tips, state: TipsState(), skills: section, now: now, calendar: calendar))
        // A long step ("Its listing adds 560 tokens ... Remove it if you don't need it.") takes two lines.
        #expect(panel.rows.allSatisfy { $0.stepLines == 2 })
        #expect(panel.tipsHeight(expanded: false) == 272)  // 16 header, 5 rows of 48, 16 more
        #expect(panel.skillsHeight == 168)  // 4 gap, 16 header, 6 rows of 22, 16 more
        let short = Tip.heavyInstructions(agent: .claude, project: "/Users/me/a", tokens: 9_000, files: 1)!
        let small = try #require(TipsPanel.make(tips: [short], state: TipsState(), skills: nil, now: now, calendar: calendar))
        #expect(small.rows.first?.stepLines == 1)
        #expect(small.tipsHeight(expanded: false) == 16 + 34)
        #expect(small.skillsHeight == 0)
        let skillsOnly = try #require(TipsPanel.make(tips: [], state: TipsState(), skills: section, now: now, calendar: calendar))
        #expect(skillsOnly.tipsHeight(expanded: false) == 0)
        #expect(skillsOnly.rows.isEmpty)
    }

    @Test func publishesOnlyOnChange() {
        var publisher = TipsPublisher()
        let tips = [cold(shop)]
        let first = publisher.update(tips: tips, state: TipsState(), skills: nil, now: now, calendar: calendar)
        #expect(first != nil)
        #expect(publisher.update(tips: tips, state: TipsState(), skills: nil, now: now, calendar: calendar) == nil)
        var state = TipsState()
        TipRules.gotIt(tips[0], in: &state, now: now)
        // Gone: the panel becomes nil, which is a change.
        #expect(publisher.update(tips: tips, state: state, skills: nil, now: now, calendar: calendar) == .some(nil))
        #expect(publisher.update(tips: tips, state: state, skills: nil, now: now, calendar: calendar) == nil)
    }

    @Test func keyShapedProjectNeverShownOrSaved() {
        let keys = [FakeSkillKeys.github, FakeSkillKeys.hex, FakeSkillKeys.mixed, FakeSkillKeys.aws,
                    FakeSkillKeys.afterUnderscore, FakeSkillKeys.glued]
        for key in keys {
            let project = "/Users/me/" + key
            let parent = "/Users/me/" + key + "/web-shop"
            #expect(TipKey.isProject(project) == false)
            #expect(TipKey.isProject(parent) == false)
            let tip = Tip.coldCache(agent: .claude, project: project, restarts: 3, rewrittenTokens: 62_000, windowMinutes: 5)
            #expect(tip == nil)
            let report = SkillReport(rows: [row("deploy")], tips: [])
            #expect(SkillSection.make(project: project, report: report) == nil)
            var state = TipsState()
            state.recordRun(skill: "deploy", project: project, known: ["deploy"], now: now, calendar: calendar)
            #expect(state.runs.isEmpty)
        }
        #expect(TipKey.isProject("/Users/me/web-shop"))
        #expect(TipKey.isProject("/Users/me/My Project 2024/api_v2"))
        #expect(TipKey.isProject("/Users/me/Workspace/visor-wt/tips-I4"))
    }

    @Test func skillSectionKeepsItsSession() {
        let section = SkillSection.make(project: shop, report: SkillReport(rows: [row("deploy")], tips: []), session: "s1")
        #expect(section?.session == "s1")
    }
}
