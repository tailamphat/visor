import Foundation
import Testing
@testable import VisorCore

func tipCalendar(_ zone: String) -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: zone)!
    return c
}

@Suite("Tip rules")
struct TipRulesTests {
    let calendar = tipCalendar("Asia/Ho_Chi_Minh")
    /// 2026-11-28 10:00 local.
    var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 10))! }

    let a = "/Users/me/octocat"
    let b = "/Users/me/hello"

    func skills(_ project: String) -> [Tip] {
        [Tip.skillUnused(agent: .claude, project: project, skill: "deploy", tokens: 120, known: tipKnown)!,
         Tip.skillUnused(agent: .claude, project: project, skill: "ship", tokens: 90, known: tipKnown)!]
    }

    func cold(_ project: String) -> Tip {
        Tip.coldCache(agent: .claude, project: project, restarts: 2, rewrittenTokens: 60_000, windowMinutes: 5)!
    }

    @Test func countsOncePerDayPerProjectAndKind() {
        var state = TipsState()
        let tips = skills(a) + [cold(a)]
        #expect(TipRules.count(tips, state: state, now: now, calendar: calendar) == 2)
        TipRules.markSeen(tips, in: &state, now: now, calendar: calendar)
        #expect(TipRules.count(tips, state: state, now: now, calendar: calendar) == 0)
        #expect(TipRules.visible(tips, state: state, now: now) == tips)
        let late = calendar.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 23, minute: 59))!
        #expect(TipRules.count(tips, state: state, now: late, calendar: calendar) == 0)
    }

    @Test func countsAgainNextDay() {
        var state = TipsState()
        let tips = skills(a)
        TipRules.markSeen(tips, in: &state, now: now, calendar: calendar)
        let tomorrow = calendar.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 0, minute: 1))!
        #expect(TipRules.count(tips, state: state, now: tomorrow, calendar: calendar) == 1)
    }

    @Test func countsAgainNextDayAcrossDST() {
        let ny = tipCalendar("America/New_York")
        var state = TipsState()
        let tips = skills(a)
        let early = ny.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 0, minute: 30))!
        TipRules.markSeen(tips, in: &state, now: early, calendar: ny)
        // The 25-hour day: 24 h later is still 1 November.
        #expect(TipRules.count(tips, state: state, now: early.addingTimeInterval(24 * 3600), calendar: ny) == 0)
        let next = ny.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 0, minute: 10))!
        #expect(TipRules.count(tips, state: state, now: next, calendar: ny) == 1)
    }

    @Test func gotItHidesSevenDays() {
        var state = TipsState()
        let tips = skills(a)
        TipRules.gotIt(tips[0], in: &state, now: now)
        #expect(TipRules.visible(tips, state: state, now: now) == [tips[1]])
        #expect(TipRules.visible(tips, state: state, now: now.addingTimeInterval(7 * 86_400 - 3600)) == [tips[1]])
        #expect(TipRules.visible(tips, state: state, now: now.addingTimeInterval(7 * 86_400)) == tips)
    }

    @Test func futureGotItDoesNotHideForever() {
        var state = TipsState()
        let tips = skills(a)
        // Pressed while the clock ran a year ahead.
        TipRules.gotIt(tips[0], in: &state, now: now.addingTimeInterval(365 * 86_400))
        #expect(TipRules.visible(tips, state: state, now: now) == tips)
        TipRules.prune(&state, now: now, calendar: calendar)
        #expect(state.dismissed.isEmpty)
    }

    @Test func offHidesKindEverywhere() throws {
        var state = TipsState()
        let tips = [cold(a), cold(b)] + skills(b)
        TipRules.turnOff(.coldCache, in: &state)
        #expect(TipRules.visible(tips, state: state, now: now) == skills(b))
        #expect(TipRules.count(tips, state: state, now: now, calendar: calendar) == 1)
        let reloaded = try JSONDecoder().decode(TipsState.self, from: JSONEncoder().encode(state))
        #expect(TipRules.visible(tips, state: reloaded, now: now.addingTimeInterval(400 * 86_400)) == skills(b))
    }

    @Test func goneSignalDisappears() {
        var state = TipsState()
        let tips = skills(a)
        TipRules.markSeen(tips, in: &state, now: now, calendar: calendar)
        #expect(TipRules.visible([tips[1]], state: state, now: now) == [tips[1]])
        #expect(TipRules.visible([], state: state, now: now).isEmpty)
    }

    @Test func pruneDropsExpired() {
        var state = TipsState()
        let tips = skills(a)
        TipRules.gotIt(tips[0], in: &state, now: now)
        TipRules.markSeen(tips, in: &state, now: now, calendar: calendar)
        TipRules.turnOff(.coldCache, in: &state)
        TipRules.prune(&state, now: now.addingTimeInterval(3600), calendar: calendar)
        #expect(state.dismissed.count == 1 && state.seen.count == 1)
        TipRules.prune(&state, now: now.addingTimeInterval(8 * 86_400), calendar: calendar)
        #expect(state.dismissed.isEmpty && state.seen.isEmpty)
        #expect(state.off == [.coldCache])
    }

    @Test func pruneKeepsSeenAfterMovingWest() {
        var state = TipsState()
        TipRules.markSeen(skills(a), in: &state, now: now, calendar: calendar)
        // Flying west: the same instant is still 27 November there.
        TipRules.prune(&state, now: now, calendar: tipCalendar("Pacific/Honolulu"))
        #expect(state.seen.count == 1)
    }

    @Test func dayKeyFollowsTheCalendar() {
        #expect(TipDay.key(now, calendar: calendar) == "2026-11-28")
        let midnight = calendar.date(from: DateComponents(year: 2026, month: 11, day: 29))!
        #expect(TipDay.key(midnight, calendar: calendar) == "2026-11-29")
        #expect(TipDay.key(midnight.addingTimeInterval(-1), calendar: calendar) == "2026-11-28")
        let ny = tipCalendar("America/New_York")
        let late = ny.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 23, minute: 30))!
        #expect(TipDay.key(late, calendar: ny) == "2026-11-01")
        #expect(TipDay.key(late.addingTimeInterval(3600), calendar: ny) == "2026-11-02")
    }
}
