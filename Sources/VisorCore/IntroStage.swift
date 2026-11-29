/// The hello in the open notch after the intro (Intro.swift): the first
/// launch's full welcome or the short hello. Each arrival is new: it waits for
/// its own view to settle (so a replay never stays dim), and the hello's timer
/// closes only its own arrival. Anything that ends it (an approval taking the
/// panel, the notch closing, a tab, Get started) ends it for good: it never
/// comes back without a new arrival.
public struct IntroStage: Equatable, Sendable {
    public enum Showing: Equatable, Sendable { case none, welcome, hello }

    public private(set) var showing: Showing = .none
    /// The latest arrival's kind, kept after it ends: the view fading out
    /// draws what it showed, never the other kind.
    public private(set) var arrived: Showing = .none
    /// Counts arrivals; the current one's number names its view and its timer.
    public private(set) var arrival = 0
    private var settled = 0

    public init() {}

    public var isShowing: Bool { showing != .none }
    /// The current arrival's view has appeared, so its words come in.
    public var isSettled: Bool { arrival > 0 && settled == arrival }

    /// The intro reached the notch: the short hello (`brief`) or the full welcome.
    @discardableResult
    public mutating func arrive(brief: Bool) -> Int {
        arrival += 1
        showing = brief ? .hello : .welcome
        arrived = showing
        return arrival
    }

    /// The view for `arrival` appeared; an older view's late call does nothing.
    public mutating func settle(arrival: Int) {
        guard arrival == self.arrival else { return }
        settled = arrival
    }

    /// The short hello's time is up. True when it closed that hello; a later
    /// arrival, or the full welcome, stays.
    public mutating func timeUp(arrival: Int) -> Bool {
        guard showing == .hello, arrival == self.arrival else { return false }
        showing = .none
        return true
    }

    /// Ends whatever shows. True when something was showing.
    @discardableResult
    public mutating func end() -> Bool {
        guard isShowing else { return false }
        showing = .none
        return true
    }
}
