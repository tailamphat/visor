import Foundation

/// What a tip is about. Raw values are saved in tips.json, so never rename one.
public enum TipKind: String, CaseIterable, Codable, Sendable {
    case coldCache, heavyInstructions, unusedMCP
    case skillUnused, skillOverlap, skillTooLong, skillNoDescription
}

/// The agents tips speak about in the first version.
public enum TipAgent: String, CaseIterable, Codable, Sendable {
    case claude, copilot
}

/// One piece of advice for one project: what was measured and the next step.
/// Wording is made here from numbers and names only, never from prompt text.
public struct Tip: Equatable, Sendable, Identifiable {
    public let kind: TipKind
    public let agent: TipAgent
    /// The session's cwd.
    public let project: String
    /// The skill or MCP server the tip is about, if any.
    public let subject: String?
    /// The measured values the wording was made from.
    public let numbers: [Int]
    /// What the row shows: every name cut by `TipName`, so the number always fits.
    public let title: String
    /// The title with full names (hover).
    public let fullTitle: String
    /// The name the title starts with, as shown ("" for a tip without one): the view lets
    /// only this part give way, so the measured part (`titleRest`) is never cut.
    public let lead: String
    public let step: String
    /// The title after `lead`.
    public var titleRest: String { String(title.dropFirst(lead.count)) }

    /// Stable per project, kind and subject: "kind|project|subject".
    public var id: String { TipKey.id(kind: kind, project: project, subject: subject) }
    /// What "once a day" counts by: "project|kind".
    public var group: String { TipKey.group(project: project, kind: kind) }

    /// Nil unless the project is a cwd and every name is a plain identifier the caller
    /// discovered (`known`: the skill or MCP server lists), so a tip never carries text
    /// the rules would refuse to save.
    init?(_ kind: TipKind, _ agent: TipAgent, _ project: String, subject: String? = nil, names: [String] = [],
          known: Set<String> = [], numbers: [Int], title: String, fullTitle: String? = nil, lead: String = "", step: String) {
        guard TipKey.isProject(project),
              (names + (subject.map { [$0] } ?? [])).allSatisfy({ TipKey.isName($0) && known.contains($0) }) else { return nil }
        (self.kind, self.agent, self.project, self.subject) = (kind, agent, project, subject)
        (self.numbers, self.title, self.fullTitle, self.lead, self.step) = (numbers, title, fullTitle ?? title, lead, step)
    }

    /// "<name><rest>" with the name cut (`TipName.shown`) and with it whole.
    private init?(_ kind: TipKind, _ agent: TipAgent, _ project: String, name: String, rest: String,
                  known: Set<String>, numbers: [Int], step: String) {
        let shown = TipName.shown(name)
        self.init(kind, agent, project, subject: name, known: known, numbers: numbers,
                  title: shown + rest, fullTitle: name + rest, lead: shown, step: step)
    }

    private static func short(_ tokens: Int) -> String { HarnessSummary.short(tokens) }

    /// T1: replies that started with a cold cache today.
    public static func coldCache(agent: TipAgent, project: String, restarts: Int, rewrittenTokens: Int, windowMinutes: Int) -> Tip? {
        Tip(.coldCache, agent, project, numbers: [restarts, rewrittenTokens, windowMinutes],
            title: restarts == 1 ? "Cache went cold once today" : "Cache went cold \(restarts) times today",
            step: "Each restart rewrote \(short(rewrittenTokens)) tokens. Replies more than \(windowMinutes) min apart start cold.")
    }

    /// T2: instruction files loaded into every session.
    public static func heavyInstructions(agent: TipAgent, project: String, tokens: Int, files: Int) -> Tip? {
        Tip(.heavyInstructions, agent, project, numbers: [tokens, files],
            title: "Instructions load \(short(tokens)) tokens every session",
            step: "Move rarely used parts of \(files == 1 ? "this file" : "these \(files) files") into skills or linked docs.")
    }

    /// T3: an MCP server listed but never called.
    public static func unusedMCP(agent: TipAgent, project: String, server: String, tokens: Int, sessions: Int, known: Set<String>) -> Tip? {
        Tip(.unusedMCP, agent, project, name: server, rest: ": unused in \(sessions) sessions", known: known,
            numbers: [tokens, sessions],
            step: "Its tools add \(short(tokens)) tokens to each session. Turn it off for this project if you don't need it.")
    }

    /// `tokens` nil: the listing gave the name without a line to measure.
    public static func skillUnused(agent: TipAgent, project: String, skill: String, tokens: Int?, known: Set<String>) -> Tip? {
        Tip(.skillUnused, agent, project, name: skill, rest: ": no runs in 30 days", known: known,
            numbers: tokens.map { [$0] } ?? [],
            step: (tokens.map { "Its listing adds \(short($0)) tokens to each session. " } ?? "") + "Remove it if you don't need it.")
    }

    public static func skillOverlap(agent: TipAgent, project: String, skill: String, other: String, known: Set<String>) -> Tip? {
        let cut = TipName.pair(skill, [other]) { "\($0) overlaps \($1[0])" }
        return Tip(.skillOverlap, agent, project, subject: skill, names: [other], known: known, numbers: [],
            title: cut.title, fullTitle: "\(skill) overlaps \(other)", lead: cut.lead,
            step: "Similar names or descriptions make the agent pick the wrong one. Merge them or make each description distinct.")
    }

    /// One tip per skill, naming every skill it overlaps (the first, then a count past two).
    public static func skillOverlap(agent: TipAgent, project: String, skill: String, others: [String], known: Set<String>) -> Tip? {
        guard let first = others.first else { return nil }
        if others.count == 1 { return skillOverlap(agent: agent, project: project, skill: skill, other: first, known: known) }
        let named = others.count == 2 ? [first, others[1]] : [first]
        let cut = TipName.pair(skill, named) { lead, names in
            "\(lead) overlaps \(names[0]) and \(names.count == 2 ? names[1] : "\(others.count - 1) more")"
        }
        return Tip(.skillOverlap, agent, project, subject: skill, names: others, known: known, numbers: [others.count],
                   title: cut.title, fullTitle: "\(skill) overlaps \(named[0]) and \(named.count == 2 ? named[1] : "\(others.count - 1) more")",
                   lead: cut.lead,
                   step: "Similar names or descriptions make the agent pick the wrong one. Merge them or make each description distinct.")
    }

    public static func skillTooLong(agent: TipAgent, project: String, skill: String, tokens: Int, limit: Int, known: Set<String>) -> Tip? {
        Tip(.skillTooLong, agent, project, name: skill, rest: ": description is \(short(tokens)) tokens", known: known,
            numbers: [tokens, limit],
            step: "Descriptions over \(short(limit)) tokens cost every session. Keep it to one or two lines.")
    }

    public static func skillNoDescription(agent: TipAgent, project: String, skill: String, known: Set<String>) -> Tip? {
        Tip(.skillNoDescription, agent, project, name: skill, rest: ": no description", known: known, numbers: [],
            step: "Without one the agent can't tell when to use it. Add a one-line description.")
    }
}

/// Names as a tip's title shows them: cut so the measured part after them always fits
/// the row (the full name is on hover). Names are ASCII (`TipKey.isName`).
public enum TipName {
    public static let maxShown = 20
    /// Each name of a title that names several (overlaps) and would pass `maxTitle`.
    public static let maxShownInPair = 14
    /// Characters of a title that fit beside Got it and x (about 272 pt at 11 pt semibold).
    public static let maxTitle = 44

    public static func shown(_ name: String, max: Int = maxShown) -> String {
        name.count > max ? String(name.prefix(max)) + "\u{2026}" : name
    }

    /// A title naming `lead` and `others`: names cut to `maxShown`, or to `maxShownInPair`
    /// when that is still longer than `maxTitle`.
    static func pair(_ lead: String, _ others: [String], _ make: (String, [String]) -> String) -> (title: String, lead: String) {
        var cut = shown(lead)
        var title = make(cut, others.map { shown($0) })
        if title.count > maxTitle {
            cut = shown(lead, max: maxShownInPair)
            title = make(cut, others.map { shown($0, max: maxShownInPair) })
        }
        return (title, cut)
    }
}

/// The keys tips are saved by, and the checks that keep anything but names out of tips.json.
enum TipKey {
    static func id(kind: TipKind, project: String, subject: String?) -> String {
        "\(kind.rawValue)|\(project)|\(subject ?? "")"
    }

    static func group(project: String, kind: TipKind) -> String { "\(project)|\(kind.rawValue)" }

    /// A skill or server name: `[A-Za-z0-9:_./@-]{1,80}`, and not shaped like a key
    /// (20+ characters mixing upper case, lower case and digits, an opaque run, a long
    /// upper-case run, or any shape KeyShapes knows, also across separators). Anything else (a sentence, a newline, a token) is never
    /// stored or shown.
    static func isName(_ name: String) -> Bool {
        let utf8 = name.utf8
        guard (1...80).contains(utf8.count) else { return false }
        var upper = false, lower = false, digit = false
        for c in utf8 {
            switch c {
            case 0x30...0x39: digit = true
            case 0x41...0x5A: upper = true
            case 0x61...0x7A: lower = true
            case 0x3A, 0x5F, 0x2E, 0x2F, 0x40, 0x2D: break
            default: return false
            }
        }
        // Mixed case with digits from 20 characters reads as a token, however it is split.
        guard !(utf8.count >= 20 && upper && lower && digit), !hasOpaqueRun(utf8), !hasUpperRun(utf8) else { return false }
        // KeyShapes wants a boundary before a key, which "_" or a letter isn't: check the
        // name with its separators as spaces too.
        let spaced = String(decoding: utf8.map { [0x3A, 0x5F, 0x2E, 0x2F, 0x40, 0x2D].contains($0) ? 0x20 : $0 }, as: UTF8.self)
        return KeyShapes.kinds(in: name).isEmpty && KeyShapes.kinds(in: spaced).isEmpty
    }

    /// 16+ upper-case letters and digits in a row, with a letter: an access key id body,
    /// even glued onto a word.
    static func hasUpperRun(_ utf8: String.UTF8View) -> Bool {
        var length = 0, letter = false
        for c in utf8 {
            switch c {
            case 0x41...0x5A: letter = true; length += 1
            case 0x30...0x39: length += 1
            default: (length, letter) = (0, false)
            }
            if length >= 16 && letter { return true }
        }
        return false
    }

    /// A segment between separators (`- _ . : / @`) of 24+ characters made only of hex,
    /// or of letters mixed with digits: a SHA or a token, which KeyShapes leaves alone
    /// on purpose (hashes are common in commands) but a name must never carry.
    static func hasOpaqueRun(_ utf8: String.UTF8View) -> Bool {
        var length = 0, hex = true, letter = false, digit = false
        func opaque() -> Bool { length >= 24 && (hex || (letter && digit)) }
        for c in utf8 {
            switch c {
            case 0x30...0x39: digit = true
            case 0x41...0x46, 0x61...0x66: letter = true
            case 0x41...0x5A, 0x61...0x7A: letter = true; hex = false
            default:
                if opaque() { return true }
                (length, hex, letter, digit) = (0, true, false, false)
                continue
            }
            length += 1
        }
        return opaque()
    }

    /// A cwd: absolute, at most 1024 bytes, no control characters, and no folder name
    /// shaped like a key (KeyShapes, also with separators as spaces, an opaque run or a
    /// long upper-case run), so such a path is never shown or saved.
    static func isProject(_ path: String) -> Bool {
        let utf8 = path.utf8
        guard utf8.first == 0x2F, utf8.count <= 1024, !utf8.contains(where: { $0 < 0x20 || $0 == 0x7F }) else { return false }
        return path.split(separator: "/").allSatisfy { part in
            let name = String(part)
            let spaced = String(decoding: name.utf8.map { [0x3A, 0x5F, 0x2E, 0x40, 0x2D].contains($0) ? 0x20 : $0 }, as: UTF8.self)
            return !hasOpaqueRun(name.utf8) && !hasUpperRun(name.utf8)
                && KeyShapes.kinds(in: name).isEmpty && KeyShapes.kinds(in: spaced).isEmpty
        }
    }

    /// "kind|project|subject" with every part valid.
    static func isID(_ id: String) -> Bool {
        guard let first = id.firstIndex(of: "|"), let last = id.lastIndex(of: "|"), first < last,
              TipKind(rawValue: String(id[..<first])) != nil else { return false }
        let subject = String(id[id.index(after: last)...])
        return isProject(String(id[id.index(after: first)..<last])) && (subject.isEmpty || isName(subject))
    }

    /// "project|kind" with both parts valid.
    static func isGroup(_ group: String) -> Bool {
        guard let last = group.lastIndex(of: "|") else { return false }
        return TipKind(rawValue: String(group[group.index(after: last)...])) != nil && isProject(String(group[..<last]))
    }
}

/// A local calendar day as "yyyy-MM-dd", read from Calendar components (no formatter).
public enum TipDay {
    public static func key(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// "2026-11-28": four digits, dash, two, dash, two.
    static func isKey(_ key: String) -> Bool {
        let b = Array(key.utf8)
        guard b.count == 10, b[4] == 0x2D, b[7] == 0x2D else { return false }
        return b.enumerated().allSatisfy { $0.offset == 4 || $0.offset == 7 || ($0.element >= 0x30 && $0.element <= 0x39) }
    }
}

/// When tips show and count. Pure: the clock and calendar are passed in.
///
/// A tip stays listed while its signal lasts (the caller passes only current tips,
/// so one whose signal is gone disappears). The "N tips" count takes each project
/// and kind at most once a day: once the list has shown it (`markSeen`), it isn't
/// counted again until the next local day. Got it hides one tip for 7 days; x turns
/// its kind off in every project for good.
public enum TipRules {
    public static let gotItHides: TimeInterval = 7 * 86_400
    /// A Got it dated later than this past now came from a clock that ran ahead (or
    /// isn't ours): it hides nothing and is dropped.
    static let clockSlack: TimeInterval = 86_400

    static func hides(_ at: Date, now: Date) -> Bool {
        at <= now.addingTimeInterval(clockSlack) && now < at.addingTimeInterval(gotItHides)
    }

    public static func visible(_ tips: [Tip], state: TipsState, now: Date) -> [Tip] {
        tips.filter { tip in
            guard !state.off.contains(tip.kind) else { return false }
            if let at = state.dismissed[tip.id], hides(at, now: now) { return false }
            return true
        }
    }

    /// Distinct projects and kinds among the visible tips not yet seen today.
    public static func count(_ tips: [Tip], state: TipsState, now: Date, calendar: Calendar) -> Int {
        let today = TipDay.key(now, calendar: calendar)
        return Set(visible(tips, state: state, now: now).map(\.group).filter { state.seen[$0] != today }).count
    }

    /// The list showed these tips: they don't count again today.
    public static func markSeen(_ tips: [Tip], in state: inout TipsState, now: Date, calendar: Calendar) {
        let today = TipDay.key(now, calendar: calendar)
        for tip in visible(tips, state: state, now: now) where TipKey.isGroup(tip.group) {
            state.seen[tip.group] = today
        }
    }

    public static func gotIt(_ tip: Tip, in state: inout TipsState, now: Date) {
        guard TipKey.isID(tip.id) else { return }
        state.dismissed[tip.id] = now
    }

    public static func turnOff(_ kind: TipKind, in state: inout TipsState) {
        state.off.insert(kind)
    }

    /// Drops Got its that have run out (or are dated in the future) and seen marks from
    /// earlier days. A mark dated after today (after flying west) stays until it's past.
    public static func prune(_ state: inout TipsState, now: Date, calendar: Calendar) {
        let today = TipDay.key(now, calendar: calendar)
        state.dismissed = state.dismissed.filter { hides($0.value, now: now) }
        state.seen = state.seen.filter { $0.value >= today }
    }
}
