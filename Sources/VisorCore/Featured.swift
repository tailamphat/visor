import Foundation

/// What Visor is for, in the words every surface uses: 3 pillars, the trust
/// line and 6 highlights. The "Featured" block at the top of docs/features.md
/// is the source; `FeaturedTests` keeps this copy word for word the same, and
/// README, website and welcome copy it. Fixed slots: a feature joins only by
/// swapping one out.
public enum Featured {
    public struct Pillar: Equatable, Sendable {
        public let title: String
        /// The README's one-liner under the title.
        public let readme: String
        /// The website hero's one-liner.
        public let website: String
    }

    public struct Highlight: Equatable, Sendable {
        public let name: String
        /// The README "Also" line after the name.
        public let readme: String
        /// The website "Why" card's title (often the name).
        public let websiteTitle: String
        /// The website "Why" card's sentence.
        public let website: String
        /// The feature's anchor in docs/features.md.
        public let anchor: String
    }

    public struct Trust: Equatable, Sendable {
        public let readme: String
        public let chips: [String]
        /// The welcome's small-type line.
        public let welcome: String
    }

    public static let pillars: [Pillar] = [
        Pillar(title: "Say yes from the notch",
               readme: "Allow, deny or always allow, with Return / A / Esc.",
               website: "Approve a command without finding the terminal."),
        Pillar(title: "Every agent at a glance",
               readme: "Claude Code, Copilot, Codex, Gemini, OpenCode, Antigravity.",
               website: "Six agent CLIs: who's working, who needs you, what each just did."),
        Pillar(title: "Know before you run out",
               readme: "Limits, pace and spend; time left in the closed notch.",
               website: "Every plan's limits and your pace, with the time left in the closed notch."),
    ]

    public static let trust = Trust(
        readme: "Stays on your Mac. No account, no AI inside, keys shown only by kind, ~0% CPU at rest.",
        chips: ["Stays on your Mac", "No account", "No AI inside", "Keys shown only by kind",
                "~0% CPU at rest", "Open source"],
        welcome: "Stays on this Mac · no account · ~0% CPU")

    /// In order; the Office stays last.
    public static let highlights: [Highlight] = [
        Highlight(name: "While you were away", readme: "one card on unlock",
                  websiteTitle: "While you were away",
                  website: "Unlock and one card says who waits, who got stuck and what finished.",
                  anchor: "while-you-were-away"),
        Highlight(name: "Stuck and clash", readme: "a peek before it costs you",
                  websiteTitle: "Stuck and clash warnings",
                  website: "A peek when an agent repeats a failing call, or two edit one file.",
                  anchor: "stuck-warning"),
        Highlight(name: "Limit handoff", readme: "who has room, and a note",
                  websiteTitle: "Limit handoff",
                  website: "When Claude is nearly out, see who has room and copy a handoff note.",
                  anchor: "limit-handoff"),
        Highlight(name: "Every token", readme: "six tools, one chart",
                  websiteTitle: "Every token, counted",
                  website: "Six tools, one chart, by model and day.",
                  anchor: "tokens"),
        Highlight(name: "Key spotted", readme: "a peek, named only by kind",
                  websiteTitle: "Key spotted",
                  website: "A peek when something shaped like a key shows up in a prompt, a command or a file, named only by its kind.",
                  anchor: "key-spotted"),
        Highlight(name: "The Office", readme: "your sessions at work",
                  websiteTitle: "The Office",
                  website: "Watch your sessions at work in a night studio, a hangar or a starship.",
                  anchor: "office"),
    ]

    /// One pillar as the first-launch welcome says it: a mark, a short title and one line.
    public struct WelcomeRow: Equatable, Sendable {
        /// The mark in its tinted circle, the same signs the closed notch uses: "!", "✓", "%".
        public let mark: String
        /// SF Symbol drawing the mark.
        public let symbol: String
        public let title: String
        public let line: String
        /// Index into `pillars`.
        public let pillar: Int
    }

    /// The first-launch welcome (Intro.swift `WelcomeView`). The "Welcome" part of the
    /// docs/features.md Featured block holds the same words; `FeaturedTests` checks both.
    public struct Welcome: Equatable, Sendable {
        public let title: String
        public let sub: String
        public let rows: [WelcomeRow]
        public let button: String
        public let trust: String

        /// Content height of the full welcome; the short hello keeps `briefHeight`.
        public static let height: Double = 260
        public static let briefHeight: Double = 112

        /// The parts that give way when the content room is short: the trust line first, then the sub line.
        public enum Part: Hashable, Sendable { case sub, trust }
        /// Room the trust line takes, with its gap; below that the sub line goes too.
        public static let trustNeed: Double = 18

        /// The content room a panel up to `maxPanel` tall gives under a notch this tall, capped at `height`.
        public static func room(notch: Double, contentTop: Double, inset: Double, maxPanel: Double) -> Double {
            max(0, min(height, maxPanel - notch - contentTop - inset))
        }

        /// Which optional parts fit in `room`; the title, rows and button always show.
        public static func parts(room: Double) -> Set<Part> {
            if room >= height { return [.sub, .trust] }
            if room >= height - trustNeed { return [.sub] }
            return []
        }
    }

    public static let welcome = Welcome(
        title: "Hi, I'm Visor",
        sub: "I'll open up here when your agents need you.",
        rows: [
            WelcomeRow(mark: "!", symbol: "exclamationmark", title: "Say yes from here",
                       line: "Allow or deny with Return or Esc, no terminal hunt.", pillar: 0),
            WelcomeRow(mark: "\u{2713}", symbol: "checkmark", title: "Every agent at once",
                       line: "Hover me to see who works, who waits, what's done.", pillar: 1),
            WelcomeRow(mark: "%", symbol: "percent", title: "Before you run out",
                       line: "Limits and pace; time left shows here when it's close.", pillar: 2),
        ],
        button: "Get started",
        trust: trust.welcome)
}
