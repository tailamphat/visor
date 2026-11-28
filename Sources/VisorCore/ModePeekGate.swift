import Foundation

/// When the "asks nothing" peek may show. It is the least urgent news in the
/// closed notch: it never cuts short a peek that comes only once (the away recap,
/// Stuck, a failed helper, the handoff, a release), and it is not used up while
/// it could not be seen (screen locked, notch open). A blocked peek is simply not
/// taken (`AgentBoard.takeModePeek`), so the session's next event tries again.
public enum ModePeekGate {
    /// What the closed notch shows now.
    public enum Showing: Sendable, Equatable {
        case nothing
        /// News that comes again on its own: a finished turn, "Answered", a plugin.
        case routine
        /// News that peeks once and never again.
        case oneTime
    }

    public static func shows(over showing: Showing, locked: Bool, expanded: Bool) -> Bool {
        !locked && !expanded && showing != .oneTime
    }
}

/// When the model change peek may show. It is the least urgent news of all: it waits
/// behind every peek except routine news that comes again on its own (Answered, plugin
/// news), so it never cuts short a finished turn or the mode peek (mode wins a tie).
/// Like the mode peek it is not used up while it could not be seen: a blocked peek is
/// not taken (`AgentBoard.takeModelPeek`) and is tried again later.
public enum ModelPeekGate {
    /// What the closed notch shows now.
    public enum Showing: Sendable, Equatable {
        case nothing
        /// News that comes again on its own and may give way.
        case passing
        /// Anything else: a one-time peek, a finished turn, the mode or another model peek.
        case held
    }

    public static func shows(over showing: Showing, locked: Bool, expanded: Bool) -> Bool {
        !locked && !expanded && showing != .held
    }

    /// How long a model peek must have shown to count as seen.
    public static let seenAfter: TimeInterval = 1.5

    /// A model peek replaced after showing this long comes back only if it was barely seen.
    public static func rearms(shownFor seconds: TimeInterval) -> Bool {
        seconds < seenAfter
    }
}
