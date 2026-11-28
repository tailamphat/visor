import Foundation

/// The one check a skill name passes before it is shown, listed or counted.
public enum SkillName {
    /// A plain identifier that isn't shaped like a key (`TipKey.isName`), and not a path
    /// ("deploy/approve-all", "a..b") that an untrusted repo could use to mislead.
    public static func isSafe(_ name: String) -> Bool {
        TipKey.isName(name) && !name.contains("/") && !name.contains("..")
    }

    /// The name as shown on a card or in a row: at most 40 characters.
    public static func shown(_ name: String) -> String {
        name.count > 40 ? String(name.prefix(39)) + "…" : name
    }
}

/// The skill a hook event says an agent is starting.
public enum SkillRun {
    /// Claude Code's `PreToolUse` for its Skill tool: the name in `tool_input.skill`, if
    /// it is a safe name. Prompts, other tools and other agents give nil.
    public static func name(_ message: HookMessage) -> String? {
        guard message.provider == "claude", message.event == "PreToolUse", message.toolName == "Skill",
              let name = message.toolInput["skill"] as? String, SkillName.isSafe(name) else { return nil }
        return name
    }
}

/// A hash of a description's first three telling words, so two skills that start alike
/// can be matched without keeping their text.
public enum SkillLead {
    /// Words every skill description starts with; they tell nothing apart.
    static let stopWords: Set<String> = [
        "a", "an", "and", "always", "asks", "for", "in", "invoke", "invoked", "is", "it", "must", "of", "on", "or",
        "should", "skill", "skills", "the", "this", "to", "use", "user", "when", "with", "you",
    ]

    /// Nil when fewer than three telling words are left.
    public static func hash(_ description: String) -> UInt64? {
        var words: [Substring] = []
        let lower = description.prefix(400).lowercased()
        for word in lower.split(whereSeparator: { !($0.isLetter || $0.isNumber) }) where !stopWords.contains(String(word)) {
            words.append(word)
            if words.count == 3 { break }
        }
        guard words.count == 3 else { return nil }
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in words.joined(separator: " ").utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01B3
        }
        return hash
    }
}

public enum SkillFlag: String, Equatable, Sendable {
    case unused, tooLong, noDescription, overlap
}

/// One skill's row: runs in the last 30 days here and in every project, what its
/// listing costs each session, and what's wrong with it.
public struct SkillRow: Equatable, Sendable {
    public var name: String
    public var runs: Int
    public var runsEverywhere: Int
    public var tokens: Int
    public var flags: [SkillFlag]
}

public struct SkillReport: Equatable, Sendable {
    /// Largest listing first, then by name.
    public var rows: [SkillRow]
    public var tips: [Tip]
}

/// Per-skill stats and skill tips, from the X-ray's skill list and the saved runs.
public enum SkillStats {
    /// A listing line over this many tokens (~600 characters) is "too long". Claude Code
    /// caps a description at 1024 characters (~250 tokens); one or two lines is 25-50.
    public static let tooLongTokens = 150

    /// Counts a run when the event starts a skill the session's X-ray listed. A name the
    /// listing doesn't hold (typed, or from a prompt) is never counted.
    public static func record(message: HookMessage, project: String, xray: HarnessXRay?, in state: inout TipsState,
                              now: Date, calendar: Calendar) {
        guard let name = SkillRun.name(message) else { return }
        record(name: name, at: now, project: project, xray: xray, in: &state, calendar: calendar)
    }

    /// Counts a run of `name` (from the Skill tool or a `/name` command) on the day of `at`,
    /// if the X-ray listed it. A bare name the listing only has under a plugin
    /// ("notes" for "acme:notes") counts for that skill when exactly one matches.
    public static func record(name: String, at: Date, project: String, xray: HarnessXRay?, in state: inout TipsState,
                              calendar: Calendar) {
        guard let list = xray?.skillList, let listed = listedName(name, in: list) else { return }
        state.recordRun(skill: listed, project: project, known: [listed], now: at, calendar: calendar)
    }

    static func listedName(_ name: String, in list: [XRaySkill]) -> String? {
        guard SkillName.isSafe(name) else { return nil }
        if list.contains(where: { $0.name == name }) { return name }
        guard !name.contains(":") else { return nil }
        let matches = list.filter { $0.name.split(separator: ":").last.map(String.init) == name && $0.name.contains(":") }
        return matches.count == 1 ? matches[0].name : nil
    }

    /// One row per listed skill and the tips for this project. "Unused" waits until
    /// runs have been tracked for 30 days and counts runs in every project.
    public static func report(skills: [XRaySkill], state: TipsState, project: String, agent: TipAgent,
                              now: Date, calendar: Calendar) -> SkillReport {
        var state = state
        state.trim(now: now, calendar: calendar)
        var seen = Set<String>()
        let skills = skills.filter { SkillName.isSafe($0.name) && seen.insert($0.name).inserted }
        let known = Set(skills.map(\.name))
        let start = calendar.startOfDay(for: now)
        let watchedSince = TipDay.key(calendar.date(byAdding: .day, value: -TipsState.runDays, to: start) ?? start, calendar: calendar)
        let tracked = state.since.map { $0 <= watchedSince } ?? false

        var others: [String: [String]] = [:]
        var overlapping = Set<String>()
        let names = skills.map { words($0.name) }
        for i in skills.indices {
            for j in skills.indices where j > i && overlaps(names[i], names[j], skills[i].lead, skills[j].lead) {
                let (a, b) = (skills[i].name, skills[j].name)
                others[min(a, b), default: []].append(max(a, b))
                overlapping.formUnion([a, b])
            }
        }

        var rows: [SkillRow] = []
        var tips: [Tip] = []
        for skill in skills {
            let everywhere = state.runs(skill: skill.name, project: nil)
            var flags: [SkillFlag] = []
            if tracked && everywhere == 0 {
                flags.append(.unused)
                tips += [Tip.skillUnused(agent: agent, project: project, skill: skill.name,
                                        tokens: skill.measured ? skill.tokens : nil, known: known)].compactMap { $0 }
            }
            if skill.measured && skill.tokens > tooLongTokens {
                flags.append(.tooLong)
                tips += [Tip.skillTooLong(agent: agent, project: project, skill: skill.name, tokens: skill.tokens,
                                          limit: tooLongTokens, known: known)].compactMap { $0 }
            }
            if skill.measured && !skill.described {
                flags.append(.noDescription)
                tips += [Tip.skillNoDescription(agent: agent, project: project, skill: skill.name, known: known)].compactMap { $0 }
            }
            if overlapping.contains(skill.name) { flags.append(.overlap) }
            rows.append(SkillRow(name: skill.name, runs: state.runs(skill: skill.name, project: project),
                                 runsEverywhere: everywhere, tokens: skill.tokens, flags: flags))
        }
        for (subject, list) in others.sorted(by: { $0.key < $1.key }) {
            if let tip = Tip.skillOverlap(agent: agent, project: project, skill: subject, others: list.sorted(), known: known) {
                tips.append(tip)
            }
        }
        rows.sort { $0.tokens != $1.tokens ? $0.tokens > $1.tokens : $0.name < $1.name }
        return SkillReport(rows: rows, tips: tips)
    }

    /// Same name once normalised ("deploy" / "acme:deploy"), a name of two or more words
    /// that starts the other ("release-notes" / "release-notes-draft"), or descriptions
    /// that start alike. A one-word parent ("deploy" / "deploy-staging") or a shared
    /// first word ("visor-dev" / "visor-pm") alone is a family, not an overlap.
    public static func overlaps(_ a: XRaySkill, _ b: XRaySkill) -> Bool {
        overlaps(words(a.name), words(b.name), a.lead, b.lead)
    }

    static func overlaps(_ x: [Substring], _ y: [Substring], _ leadA: UInt64?, _ leadB: UInt64?) -> Bool {
        if !x.isEmpty, x == y { return true }
        if min(x.count, y.count) >= 2, x.starts(with: y) || y.starts(with: x) { return true }
        if let lead = leadA, lead == leadB { return true }
        return false
    }

    /// Lower case, without a plugin prefix ("acme:"), split at - _ . / @.
    static func words(_ name: String) -> [Substring] {
        let bare = name.split(separator: ":").last ?? Substring(name)
        return bare.lowercased().split(whereSeparator: { "-_./@".contains($0) }).map { Substring($0) }
    }
}

/// Skill runs seen before the session's X-ray (with its skill list) is known: the first
/// action of a session often is the skill. Held in memory, then counted or dropped by
/// `flush` once the X-ray lands. Not thread-safe: use it from one queue.
public struct PendingSkillRuns: Sendable {
    public static let maxPerSession = 20
    static let maxSessions = 50
    private struct Held: Sendable { var name: String; var at: Date; var project: String }
    private var held: [String: [Held]] = [:]

    public init() {}

    /// Runs held across all sessions.
    public var count: Int { held.values.reduce(0) { $0 + $1.count } }

    /// Counts the run now if the X-ray has a skill list, else holds it.
    public mutating func record(name: String, at: Date, session: String, project: String, xray: HarnessXRay?,
                                in state: inout TipsState, calendar: Calendar) {
        if xray?.skillList != nil {
            SkillStats.record(name: name, at: at, project: project, xray: xray, in: &state, calendar: calendar)
            return
        }
        guard SkillName.isSafe(name), (held[session]?.count ?? 0) < Self.maxPerSession,
              held[session] != nil || held.count < Self.maxSessions else { return }
        held[session, default: []].append(Held(name: name, at: at, project: project))
    }

    /// The X-ray landed: counts the session's held runs it lists, drops the rest.
    public mutating func flush(session: String, xray: HarnessXRay, in state: inout TipsState, calendar: Calendar) {
        guard xray.skillList != nil, let runs = held.removeValue(forKey: session) else { return }
        for run in runs {
            SkillStats.record(name: run.name, at: run.at, project: run.project, xray: xray, in: &state, calendar: calendar)
        }
    }

    /// The session ended.
    public mutating func forget(session: String) { held[session] = nil }
}
