import Foundation

/// One tip as the X-ray lists it: the tip, its project's folder name and its agent.
/// Line 1 is the title with Got it and x; under it "web-shop · <next step>" on one or
/// two lines, so the title keeps its room and the step is never cut short.
public struct TipRow: Equatable, Sendable, Identifiable {
    /// Width in points of "project · step" lines (about 363 pt at 10 pt, a little kept spare).
    public static let stepWidth = 360.0
    /// Without a measure: characters that surely fit one line.
    static let charsPerLine = 70
    static let maxProject = 16
    public let tip: Tip
    /// The cwd's last part ("web-shop"), cut to 15 characters + "…" past 16.
    public let project: String
    /// "Claude Code" or "Copilot CLI", for the agent mark.
    public let agentName: String
    /// 1 or 2: lines the project and the next step take, so a one-line step leaves no gap.
    public let stepLines: Int
    public var id: String { tip.id }
    /// Title, spacing and the step lines.
    public var height: Double { TipsPanel.tipTitle + TipsPanel.tipSpacing + Double(stepLines) * TipsPanel.tipStep }

    /// The line text the step row draws.
    public var stepText: String { project + " · " + tip.step }

    /// `width` measures text at the step's font (points); without it, a character count.
    init(_ tip: Tip, width: ((String) -> Double)? = nil) {
        self.tip = tip
        let name = (tip.project as NSString).lastPathComponent
        project = name.count > Self.maxProject ? String(name.prefix(Self.maxProject - 1)) + "…" : name
        agentName = tip.agent == .copilot ? "Copilot CLI" : "Claude Code"
        let text = project + " · " + tip.step
        let fits = width.map { $0(text) <= Self.stepWidth } ?? (text.count <= Self.charsPerLine)
        stepLines = fits ? 1 : 2
    }
}

/// What a skill row says after its tokens: the first fault, or how often it ran here.
public struct SkillLabel: Equatable, Sendable {
    public let text: String
    /// A fault (shown as a badge), not a run count.
    public let flagged: Bool
}

/// One skill row in the X-ray.
public struct SkillLine: Equatable, Sendable, Identifiable {
    public let name: String
    public let tokens: Int
    /// The bar's width against the largest listing shown (0...1).
    public let scale: Double
    public let label: SkillLabel
    public let help: String
    public var id: String { name }
}

/// The X-ray's "Skills in <project>" part: the largest listings of one project.
public struct SkillSection: Equatable, Sendable {
    public static let maxRows = 6
    public let project: String
    public let projectName: String
    /// The session whose X-ray listed them (its row shows as selected).
    public let session: String?
    /// Every listed skill, shown or not.
    public let count: Int
    public let rows: [SkillLine]
    public let more: Int

    /// Nil when the project lists no skills or its path isn't one tips may show
    /// (`TipKey.isProject`). Rows come largest first (`SkillStats.report`).
    public static func make(project: String, report: SkillReport, session: String? = nil) -> SkillSection? {
        guard !report.rows.isEmpty, TipKey.isProject(project) else { return nil }
        let shown = report.rows.prefix(maxRows)
        let biggest = Double(max(1, shown.map(\.tokens).max() ?? 1))
        let lines = shown.map { row in
            SkillLine(name: SkillName.shown(row.name), tokens: row.tokens, scale: Double(row.tokens) / biggest,
                      label: label(row), help: help(row))
        }
        return SkillSection(project: project, projectName: (project as NSString).lastPathComponent, session: session,
                            count: report.rows.count, rows: Array(lines), more: report.rows.count - lines.count)
    }

    public static func label(_ row: SkillRow) -> SkillLabel {
        switch row.flags.first {
        case .unused: return SkillLabel(text: "unused 30d", flagged: true)
        case .overlap: return SkillLabel(text: "overlaps", flagged: true)
        case .tooLong: return SkillLabel(text: "too long", flagged: true)
        case .noDescription: return SkillLabel(text: "no description", flagged: true)
        case nil: return SkillLabel(text: row.runs == 1 ? "1 run" : "\(row.runs) runs", flagged: false)
        }
    }

    public static func help(_ row: SkillRow) -> String {
        "\(SkillName.shown(row.name)): about \(HarnessSummary.grouped(row.tokens)) tokens listed every session\n"
            + "\(row.runs) here, \(row.runsEverywhere) everywhere in 30 days"
    }
}

/// What the Harness line and its X-ray show of the tips: the "· N tips" count, the rows
/// (at most `maxTips`) and the skills part, with every height fixed so the panel can
/// count them and never cut a row.
public struct TipsPanel: Equatable, Sendable {
    public static let maxTips = 5
    public static let headerHeight = 16.0
    public static let tipTitle = 18.0
    public static let tipStep = 14.0
    public static let tipSpacing = 2.0
    public static let moreHeight = 16.0
    public static let skillRowHeight = 22.0
    /// Above a part that follows another.
    public static let sectionGap = 4.0

    /// Every tip not hidden by Got it or turned off: the line says this many, the list holds them all.
    public var count: Int { rows.count }
    /// All visible tips; the list shows the first `maxTips` until "+N more" is pressed.
    public let rows: [TipRow]
    public let skills: SkillSection?

    /// Rows behind "+N more" while folded.
    public var more: Int { max(0, rows.count - Self.maxTips) }

    /// "3 tips" after "Harness · …"; nil without tips. The same number as the list's header.
    public var lineSuffix: String? {
        count == 0 ? nil : count == 1 ? "1 tip" : "\(count) tips"
    }

    /// The rows drawn: all when expanded, else the first `maxTips`.
    public func shown(expanded: Bool) -> [TipRow] {
        expanded ? rows : Array(rows.prefix(Self.maxTips))
    }

    /// The tips part: header, the drawn rows and the "+N more" / "Show fewer" row; 0 without tips.
    public func tipsHeight(expanded: Bool) -> Double {
        guard !rows.isEmpty else { return 0 }
        return Self.headerHeight + shown(expanded: expanded).reduce(0) { $0 + $1.height } + (more > 0 ? Self.moreHeight : 0)
    }

    /// The skills part with its gap above (it always follows the session bars); 0 without skills.
    public var skillsHeight: Double {
        guard let skills else { return 0 }
        return Self.sectionGap + Self.headerHeight + Double(skills.rows.count) * Self.skillRowHeight
            + (skills.more > 0 ? Self.moreHeight : 0)
    }

    /// Nil when there is nothing to show: no visible tip and no skills.
    /// `width` measures a step line at its font (`TipRow.stepWidth`); nil counts characters.
    public static func make(tips: [Tip], state: TipsState, skills: SkillSection?, now: Date, calendar: Calendar,
                            width: ((String) -> Double)? = nil) -> TipsPanel? {
        let visible = TipRules.visible(tips, state: state, now: now)
        guard !visible.isEmpty || skills != nil else { return nil }
        return TipsPanel(rows: visible.map { TipRow($0, width: width) }, skills: skills)
    }
}

/// Hands on a new panel only when what the X-ray shows changed: the tips through
/// `TipFeed`, then the finished panel (state changes like Got it move it too).
public struct TipsPublisher: Sendable {
    private var feed = TipFeed()
    private var last: TipsPanel??

    public init() {}

    /// `.some(panel)` (possibly `.some(nil)`: nothing to show) when it changed, else nil.
    public mutating func update(tips: [Tip], state: TipsState, skills: SkillSection?, now: Date, calendar: Calendar,
                                width: ((String) -> Double)? = nil) -> TipsPanel?? {
        _ = feed.update(tips)
        let panel = TipsPanel.make(tips: tips, state: state, skills: skills, now: now, calendar: calendar, width: width)
        if let last, last == panel { return nil }
        last = .some(panel)
        return .some(panel)
    }
}

/// A live session as the tips see it.
public struct TipSession: Equatable, Sendable {
    public var id: String
    public var agent: TipAgent
    public var cwd: String
    public var xray: HarnessXRay?

    public init(id: String, agent: TipAgent, cwd: String, xray: HarnessXRay?) {
        (self.id, self.agent, self.cwd, self.xray) = (id, agent, cwd, xray)
    }
}

/// Builds each live project's signals from what the app holds. Pure.
public enum TipSources {
    /// One `ProjectSignals` per cwd with a live session, ordered by cwd: today's cold
    /// restarts (ended sessions of the project included), the project's biggest Claude
    /// X-ray, its Copilot instruction size, and the unused servers its sessions found.
    ///
    /// Unused servers merge across the project's Claude sessions: a session's advice counts
    /// only for servers its own X-ray lists, and any one such session is enough, whichever
    /// session is biggest; a session without the server neither hides nor makes the tip.
    /// Servers called in the project within the window (`state.mcpCalls`, kept across
    /// restarts) are left out.
    public static func projects(sessions: [TipSession], ledger: ColdRestartLedger, copilot: [String: CopilotInstructionSize],
                                advice: [String: [MCPAdvice]], state: TipsState = TipsState(),
                                now: Date, calendar: Calendar) -> [ProjectSignals] {
        let byProject = Dictionary(grouping: sessions, by: \.cwd)
        return byProject.keys.sorted().map { project in
            let live = byProject[project] ?? []
            var signals = ProjectSignals(project: project)
            signals.cold = ledger.today(project: project, now: now, calendar: calendar)
            signals.claudeXRay = live.filter { $0.agent == .claude }.compactMap(\.xray).max { $0.total < $1.total }
            if live.contains(where: { $0.agent == .copilot }) { signals.copilotInstructions = copilot[project] }
            let called = Set(state.calledServers(project: project, now: now, calendar: calendar).map(XRayScanner.key))
            var byServer: [String: MCPAdvice] = [:]
            for session in live where session.agent == .claude {
                let listed = mcpNames([session])
                signals.mcpKnown.formUnion(listed)
                for item in advice[session.id] ?? [] where listed.contains(MCPTool.sanitised(item.server))
                    && !called.contains(XRayScanner.key(MCPTool.sanitised(item.server))) {
                    if let kept = byServer[item.server], kept.tokens >= item.tokens { continue }
                    byServer[item.server] = item
                }
            }
            signals.mcpAdvice = byServer.keys.sorted().compactMap { byServer[$0] }
            return signals
        }
    }

    /// The MCP server names the sessions' X-rays list, as Claude Code writes them in tool
    /// names: the allowlist for tips and saved calls.
    public static func mcpNames(_ sessions: [TipSession]) -> Set<String> {
        Set(sessions.flatMap { $0.xray?.mcp.map { MCPTool.sanitised($0.name) } ?? [] })
    }

    /// The advice without the server this tool call used.
    public static func dropAnswered(_ advice: [MCPAdvice], tool: String) -> [MCPAdvice] {
        advice.filter { !$0.isAnswered(byTool: tool) }
    }

    public typealias SkillSource = (session: String, project: String, skills: [XRaySkill])

    /// One source per project tips may show (`TipKey.isProject`): its Claude session with the
    /// biggest X-ray among those that listed skills. A session without a list never hides them.
    /// Biggest first.
    public static func skillSources(sessions: [TipSession]) -> [SkillSource] {
        var best: [String: TipSession] = [:]
        for session in sessions where session.agent == .claude && !(session.xray?.skillList ?? []).isEmpty
            && TipKey.isProject(session.cwd) {
            if let kept = best[session.cwd], (kept.xray?.total ?? 0, session.id) >= (session.xray?.total ?? 0, kept.id) { continue }
            best[session.cwd] = session
        }
        return best.values.sorted { ($0.xray?.total ?? 0, $1.cwd) > ($1.xray?.total ?? 0, $0.cwd) }
            .map { ($0.id, $0.cwd, $0.xray?.skillList ?? []) }
    }

    /// Whose skills the X-ray's rows show: the selected session if it is a source, else the
    /// biggest source.
    public static func skillSource(sessions: [TipSession], selected: String?) -> SkillSource? {
        let sources = skillSources(sessions: sessions)
        if let selected, let pick = sessions.first(where: { $0.id == selected }), let list = pick.xray?.skillList,
           !list.isEmpty, TipKey.isProject(pick.cwd) {
            return (pick.id, pick.cwd, list)
        }
        return sources.first
    }
}

/// Which Copilot project folders to measure: only a (session, cwd) pair not seen before,
/// so a size is read when a Copilot session appears or moves, never again on a tick.
public struct CopilotWatch: Sendable {
    private var pairs: Set<String> = []
    private var cwds: Set<String> = []

    public init() {}

    /// Folders to measure now, and folders no Copilot session works in any more.
    public mutating func changes(_ sessions: [TipSession]) -> (measure: [String], drop: [String]) {
        let copilot = sessions.filter { $0.agent == .copilot }
        let live = Set(copilot.map { "\($0.id)|\($0.cwd)" })
        let measure = Set(copilot.filter { !pairs.contains("\($0.id)|\($0.cwd)") }.map(\.cwd))
        let liveCwds = Set(copilot.map(\.cwd))
        let drop = cwds.subtracting(liveCwds)
        (pairs, cwds) = (live, liveCwds)
        return (measure.sorted(), drop.sorted())
    }
}

extension TipsState {
    /// Debug builds' `_tip` `"tracked"`: pretend runs were counted from `days` ago, so
    /// "no runs in 30 days" can be shown without waiting a month.
    public mutating func backdateTracking(days: Int, now: Date, calendar: Calendar) {
        let start = calendar.startOfDay(for: now)
        guard days >= 0, let day = calendar.date(byAdding: .day, value: -days, to: start) else { return }
        since = TipDay.key(day, calendar: calendar)
    }
}

/// One skill run, seen twice: the `/name` command line and the Skill tool hook for the
/// same run land within seconds of each other. Counts it once. Not thread-safe.
public struct SkillRunDedupe: Sendable {
    public enum Source: Sendable { case hook, slash }
    /// A run from the other source this close in time is the same run.
    public static let window: TimeInterval = 10
    static let maxPerSession = 50
    private struct Seen: Sendable { var skill: String; var at: Date; var source: Source; var paired: Bool }
    private var seen: [String: [Seen]] = [:]

    public init() {}

    /// False when this is the other half of a run already counted.
    public mutating func admit(session: String, skill: String, at: Date, from source: Source) -> Bool {
        let bare = skill.split(separator: ":").last.map(String.init) ?? skill
        var list = seen[session] ?? []
        if let i = list.firstIndex(where: { !$0.paired && $0.skill == bare && $0.source != source
                                            && abs($0.at.timeIntervalSince(at)) <= Self.window }) {
            list[i].paired = true
            seen[session] = list
            return false
        }
        list.append(Seen(skill: bare, at: at, source: source, paired: false))
        seen[session] = Array(list.suffix(Self.maxPerSession))
        return true
    }

    public mutating func forget(session: String) { seen[session] = nil }
}
