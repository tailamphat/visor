import Foundation

/// Cards that arrive while the notch is busy, kept until it is free instead of
/// being lost. Nothing here ever takes over a panel you are using:
///
/// - "Limit is back": arriving while the panel is open (any tab, the welcome,
///   another card), behind an approval, while a turn summary waits on its done
///   peek, or while the screen is locked, it is held, one per agent and limit,
///   and shows the normal way (the notch opens on it) once the notch is free.
///   A held reading goes stale after `maxAge` or once its next reset passed.
/// - Turn summary: it belongs to the turn's "done" peek and shows only when the
///   notch is opened during that peek. A turn that ends while the panel is open
///   is held with its peek; closing while that peek still shows makes the
///   summary ready, the same as for a turn that ended with the notch closed.
///
/// In memory only. Approvals and questions never pass through here.
public struct HeldCards: Equatable, Sendable {
    /// More than this many held limit cards drops the oldest.
    public static let maxLimits = 8
    /// A held "limit is back" older than this is dropped unseen.
    public static let maxAge: TimeInterval = 15 * 60

    /// What the notch is doing, as far as a held card cares.
    public struct Screen: Equatable, Sendable {
        public var expanded: Bool
        public var showsCard: Bool
        /// A turn summary waits for the next open (its done peek shows).
        public var summaryReady: Bool
        public var locked: Bool

        public init(expanded: Bool = false, showsCard: Bool = false, summaryReady: Bool = false, locked: Bool = false) {
            self.expanded = expanded
            self.showsCard = showsCard
            self.summaryReady = summaryReady
            self.locked = locked
        }

        /// Nothing on screen a "limit is back" card would cover or shadow.
        public var free: Bool { !expanded && !showsCard && !summaryReady && !locked }
    }

    /// What follows a close.
    public enum Next: Equatable, Sendable {
        /// Show the oldest held limit card once the close settles.
        case limitSoon
        /// Nothing held can show now: news that waited for the close may.
        case modelPeeks
    }

    private struct Held: Equatable, Sendable {
        var back: LimitReturn
        var at: Date
    }

    private var held: [Held] = []
    /// A summary waiting for the notch to close during its done peek.
    public private(set) var summary: FinishedTurn?
    /// A turn that ended while a "limit is back" card was on screen: its done
    /// peek (and summary) play once the card has gone, never unseen under it.
    public private(set) var done: FinishedTurn?

    public init() {}

    /// Held "limit is back" cards, oldest first.
    public var limits: [LimitReturn] { held.map(\.back) }

    /// A limit came back: the card to show now, or nil when it is held.
    public mutating func limitBack(_ back: LimitReturn, screen: Screen, at now: Date) -> LimitReturn? {
        guard !screen.free else { return back }
        if let index = held.firstIndex(where: { $0.back.agent == back.agent && $0.back.title == back.title }) {
            held[index] = Held(back: back, at: now)
        } else {
            held.append(Held(back: back, at: now))
            if held.count > Self.maxLimits { held.removeFirst(held.count - Self.maxLimits) }
        }
        return nil
    }

    /// The oldest held card that is still fresh, once the notch is free; stale ones go.
    public mutating func nextLimit(screen: Screen, at now: Date) -> LimitReturn? {
        dropStale(at: now)
        guard screen.free, !held.isEmpty else { return nil }
        return held.removeFirst().back
    }

    /// The notch closed. `summary`: a held summary whose own done peek still
    /// shows, ready for the next open. A ready summary comes first: a held limit
    /// card waits for its peek to end, so it never covers or hides the summary.
    public mutating func afterClose(showingDone: FinishedTurn?, screen: Screen, at now: Date) -> (summary: FinishedTurn?, next: Next) {
        let ready = summaryAtClose(showingDone: showingDone)
        var screen = screen
        if ready != nil { screen.summaryReady = true }
        return (ready, next(screen: screen, at: now))
    }

    /// Whether a held limit card can show now (stale ones go first). Asked after
    /// a close, when a peek ends, at unlock and once an approval is answered.
    public mutating func next(screen: Screen, at now: Date) -> Next {
        dropStale(at: now)
        return screen.free && !held.isEmpty ? .limitSoon : .modelPeeks
    }

    /// A turn ended. While a "limit is back" card is on screen its done peek
    /// would run out unseen under the card: it waits (true), the newest one only.
    public mutating func turnEnded(_ turn: FinishedTurn, limitCardShows: Bool) -> Bool {
        guard limitCardShows else { return false }
        done = turn
        return true
    }

    /// The turn whose done peek waited for the card, given once the notch is closed.
    public mutating func waitingDone(screen: Screen) -> FinishedTurn? {
        guard !screen.expanded, !screen.showsCard, let turn = done else { return nil }
        done = nil
        return turn
    }

    /// A turn finished. Held only when its peek showed, the panel was open and
    /// the turn changed something; a closed notch takes the summary at once
    /// (`KeyNotice.takesSummary`).
    public mutating func finished(_ turn: FinishedTurn, peekShown: Bool, expanded: Bool) {
        summary = peekShown && expanded && !turn.stats.isEmpty ? turn : nil
    }

    /// The notch closed: the held summary, given once, if its own done peek still shows.
    public mutating func summaryAtClose(showingDone: FinishedTurn?) -> FinishedTurn? {
        defer { summary = nil }
        guard let summary, let showingDone, showingDone == summary else { return nil }
        return summary
    }

    /// The done peek ended or was replaced: its held summary goes with it.
    public mutating func peekEnded() {
        summary = nil
    }

    private mutating func dropStale(at now: Date) {
        held.removeAll { now.timeIntervalSince($0.at) > Self.maxAge || ($0.back.nextReset.map { $0 <= now } ?? false) }
    }
}
