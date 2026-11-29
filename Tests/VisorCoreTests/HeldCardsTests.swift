import Foundation
import Testing
@testable import VisorCore

/// Cards that arrive while the notch is open wait for it to close instead of being lost.
@Suite("Held cards")
struct HeldCardsTests {
    typealias Screen = HeldCards.Screen
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    static let open = HeldCards.Screen(expanded: true)
    static let closed = HeldCards.Screen()
    func back(_ agent: String = "Claude Code", _ title: String = "Session (5h)", left: Double = 100) -> LimitReturn {
        LimitReturn(agent: agent, title: title, percentLeft: left, ranOutAt: nil, nextReset: nil)
    }

    func turn(_ session: String = "s1", stats: Bool = true) -> FinishedTurn {
        var turnStats = TurnStats()
        if stats {
            turnStats.record(HookMessage(event: "PreToolUse", pid: 1, payload: [
                "session_id": session, "tool_name": "Write",
                "tool_input": ["file_path": "/Users/me/web-shop/a.txt", "content": "one\ntwo"]]))
        }
        return FinishedTurn(agent: "Claude Code", project: "web-shop", duration: 30, sessionID: session,
                            cwd: "/Users/me/web-shop", stats: turnStats)
    }

    @Test func limitBackWhileClosedShowsNow() {
        var held = HeldCards()
        expectTrue(held.limitBack(back(), screen: Self.closed, at: t0) == back())
        expectTrue(held.limits.isEmpty)
    }

    @Test func limitBackWhileOpenIsHeldNotDropped() {
        var held = HeldCards()
        expectTrue(held.limitBack(back(), screen: Self.open, at: t0) == nil)
        expectTrue(held.limits == [back()])
    }

    @Test func limitBackBehindApprovalIsHeld() {
        var held = HeldCards()
        expectTrue(held.limitBack(back(), screen: Screen(showsCard: true), at: t0) == nil)
        expectTrue(held.limits == [back()])
    }

    @Test func closingShowsTheOldestHeldCard() {
        var held = HeldCards()
        _ = held.limitBack(back("Claude Code"), screen: Self.open, at: t0)
        _ = held.limitBack(back("Copilot CLI", "Premium"), screen: Self.open, at: t0)
        expectTrue(held.nextLimit(screen: Self.open, at: t0) == nil, "still open: keeps them")
        expectTrue(held.nextLimit(screen: Screen(showsCard: true), at: t0) == nil, "an approval shows: keeps them")
        expectTrue(held.limits.count == 2)
        expectTrue(held.nextLimit(screen: Self.closed, at: t0) == back("Claude Code"))
        expectTrue(held.nextLimit(screen: Self.closed, at: t0) == back("Copilot CLI", "Premium"))
        expectTrue(held.nextLimit(screen: Self.closed, at: t0) == nil)
    }

    @Test func sameLimitReplacesItsHeldReading() {
        var held = HeldCards()
        _ = held.limitBack(back(left: 80), screen: Self.open, at: t0)
        _ = held.limitBack(back("Copilot CLI", "Premium"), screen: Self.open, at: t0)
        _ = held.limitBack(back(left: 100), screen: Self.open, at: t0)
        expectTrue(held.limits == [back(left: 100), back("Copilot CLI", "Premium")])
    }

    @Test func heldCardsAreCapped() {
        var held = HeldCards()
        for i in 0..<10 { _ = held.limitBack(back("Agent \(i)"), screen: Self.open, at: t0) }
        expectTrue(held.limits.count == HeldCards.maxLimits)
        expectTrue(held.limits.first == back("Agent 2"), "the oldest two dropped")
        expectTrue(held.limits.last == back("Agent 9"))
    }

    @Test func summaryWhileOpenWaitsForClose() {
        var held = HeldCards()
        let done = turn()
        held.finished(done, peekShown: true, expanded: true)
        expectTrue(held.summary == done)
        expectTrue(held.summaryAtClose(showingDone: done) == done)
        expectTrue(held.summary == nil, "given once")
        expectTrue(held.summaryAtClose(showingDone: done) == nil)
    }

    @Test func heldSummaryGoesWithItsPeek() {
        var held = HeldCards()
        held.finished(turn(), peekShown: true, expanded: true)
        held.peekEnded()
        expectTrue(held.summaryAtClose(showingDone: turn()) == nil, "its peek ended")

        held.finished(turn(), peekShown: true, expanded: true)
        expectTrue(held.summaryAtClose(showingDone: turn("s2")) == nil, "another turn's peek shows")
        held.finished(turn(), peekShown: true, expanded: true)
        expectTrue(held.summaryAtClose(showingDone: nil) == nil, "no done peek shows")
    }

    @Test func summaryWithoutStatsIsNotHeld() {
        var held = HeldCards()
        held.finished(turn(stats: false), peekShown: true, expanded: true)
        expectTrue(held.summary == nil, "nothing changed")
        held.finished(turn(), peekShown: false, expanded: true)
        expectTrue(held.summary == nil, "a key peek kept the notch")
        held.finished(turn(), peekShown: true, expanded: false)
        expectTrue(held.summary == nil, "closed: the summary is taken at once, not held")
    }

    /// Gate finding 1: a held limit card never opens over a summary waiting on
    /// its done peek (the open panel would show the summary and hide the card).
    @Test func readySummaryComesBeforeAHeldLimit() {
        var held = HeldCards()
        let done = turn()
        held.finished(done, peekShown: true, expanded: true)
        _ = held.limitBack(back(), screen: Self.open, at: t0)
        let after = held.afterClose(showingDone: done, screen: Self.closed, at: t0)
        expectTrue(after.summary == done)
        expectTrue(after.next == .modelPeeks, "the limit card waits for the peek")
        expectTrue(held.nextLimit(screen: Screen(summaryReady: true), at: t0) == nil)
        expectTrue(held.limits == [back()], "still held")
        expectTrue(held.nextLimit(screen: Self.closed, at: t0) == back(), "after the peek")
    }

    @Test func limitBackWhileASummaryWaitsIsHeld() {
        var held = HeldCards()
        expectTrue(held.limitBack(back(), screen: Screen(summaryReady: true), at: t0) == nil)
        expectTrue(held.limits == [back()])
    }

    @Test func closingWithAHeldLimitShowsItSoon() {
        var held = HeldCards()
        _ = held.limitBack(back(), screen: Self.open, at: t0)
        let after = held.afterClose(showingDone: nil, screen: Self.closed, at: t0)
        expectTrue(after.summary == nil && after.next == .limitSoon)
        var empty = HeldCards()
        expectTrue(empty.afterClose(showingDone: nil, screen: Self.closed, at: t0).next == .modelPeeks)
    }

    /// Gate finding 2: nothing plays behind the lock screen; it waits for unlock.
    @Test func lockedHoldsUntilUnlock() {
        var held = HeldCards()
        expectTrue(held.limitBack(back(), screen: Screen(locked: true), at: t0) == nil)
        expectTrue(held.afterClose(showingDone: nil, screen: Screen(locked: true), at: t0).next == .modelPeeks)
        expectTrue(held.nextLimit(screen: Screen(locked: true), at: t0) == nil)
        expectTrue(held.nextLimit(screen: Self.closed, at: t0) == back())
    }

    /// Gate finding 3: a held reading goes stale after 15 min or past its next reset.
    @Test func staleHeldReadingsAreDropped() {
        var held = HeldCards()
        _ = held.limitBack(back(), screen: Self.open, at: t0)
        expectTrue(held.nextLimit(screen: Self.closed, at: t0 + HeldCards.maxAge + 1) == nil)
        expectTrue(held.limits.isEmpty)

        let resets = LimitReturn(agent: "Claude Code", title: "Session (5h)", percentLeft: 100, ranOutAt: nil, nextReset: t0 + 60)
        _ = held.limitBack(resets, screen: Self.open, at: t0)
        expectTrue(held.nextLimit(screen: Self.closed, at: t0 + 61) == nil, "its next reset passed")

        _ = held.limitBack(back(), screen: Self.open, at: t0)
        expectTrue(held.nextLimit(screen: Self.closed, at: t0 + HeldCards.maxAge) == back(), "fresh enough")
    }

    /// QA case 6: staleness runs on the clock passed in, so a test can move it.
    @Test func staleCheckUsesTheGivenClock() {
        var held = HeldCards()
        _ = held.limitBack(back(), screen: Self.open, at: t0)
        expectTrue(held.next(screen: Self.closed, at: t0 + HeldCards.maxAge - 1) == .limitSoon)
        expectTrue(held.next(screen: Self.closed, at: t0 + HeldCards.maxAge + 1) == .modelPeeks, "stale: dropped")
        expectTrue(held.limits.isEmpty)
    }

    /// QA case 11: a held card waits behind an approval that came while the panel
    /// was open, and shows once the approval is answered, closed or not yet.
    @Test func heldCardShowsAfterTheApprovalIsAnswered() {
        var held = HeldCards()
        _ = held.limitBack(back(), screen: Self.open, at: t0)
        let behind = held.afterClose(showingDone: nil, screen: Screen(showsCard: true), at: t0)
        expectTrue(behind.next == .modelPeeks, "the approval card is up")
        expectTrue(held.next(screen: Screen(showsCard: true), at: t0) == .modelPeeks)
        expectTrue(held.limits == [back()], "kept")
        expectTrue(held.next(screen: Self.closed, at: t0) == .limitSoon, "answered, notch closed")
        expectTrue(held.nextLimit(screen: Self.closed, at: t0) == back())
    }

    /// QA case 15: a turn that ends while a limit card is on screen keeps its done
    /// peek and summary for after the card.
    @Test func turnEndingUnderALimitCardWaitsForIt() {
        var held = HeldCards()
        let done = turn()
        expectTrue(held.turnEnded(done, limitCardShows: true), "held")
        expectTrue(held.waitingDone(screen: Self.open) == nil, "the card still shows")
        expectTrue(held.waitingDone(screen: Self.closed) == done)
        expectTrue(held.waitingDone(screen: Self.closed) == nil, "given once")
        expectTrue(!held.turnEnded(done, limitCardShows: false), "no card: the peek shows now")
        expectTrue(held.waitingDone(screen: Self.closed) == nil)
    }

    @Test func newerTurnUnderTheCardReplacesTheWaitingOne() {
        var held = HeldCards()
        _ = held.turnEnded(turn("s1"), limitCardShows: true)
        _ = held.turnEnded(turn("s2"), limitCardShows: true)
        expectTrue(held.waitingDone(screen: Self.closed) == turn("s2"))
    }
}
