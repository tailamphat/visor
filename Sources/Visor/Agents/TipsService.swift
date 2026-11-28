import CoreText
import Foundation
import VisorCore

/// Tips: owns tips.json (`TipsStore`) and turns what Visor already measures into the
/// Harness line's "· N tips", the X-ray's tip rows and its skill rows.
///
/// Everything here is event-driven: the app hands over a cost read, an X-ray, a Skill
/// hook, a change of sessions or a button press; the work (signals, skill report,
/// rules) runs on the serial `visor.tips` queue, and the model is written on the main
/// thread only when the shown panel changed (`TipsPublisher`). No timers.
final class TipsService: @unchecked Sendable {
    /// Skill runs seen before their session's X-ray; touched only inside `store.update`,
    /// which runs its changes one at a time on the store's own queue.
    private final class Pending: @unchecked Sendable { var runs = PendingSkillRuns() }

    private let store: TipsStore
    private let pending = Pending()
    private let queue = DispatchQueue(label: "visor.tips", qos: .utility)
    private let calendar = Calendar.autoupdatingCurrent
    private let publish: @Sendable (TipsPanel?) -> Void

    // Used on `queue` only.
    private var sessions: [TipSession] = []
    private var ledger = ColdRestartLedger()
    private var advice: [String: [MCPAdvice]] = [:]
    private var copilot: [String: CopilotInstructionSize] = [:]
    private var watch = CopilotWatch()
    private var selected: String?
    private var publisher = TipsPublisher()
    /// A `/skill` command and its Skill hook are one run.
    private var dedupe = SkillRunDedupe()
    /// Debug builds' `_tip` fakes, listed with the real tips (always empty in release builds).
    private var fakes: [Tip] = []

    // Used on the main thread only.
    private var lastSessions: [String] = []
    private var lastIDs: Set<String> = []

    /// `publish` runs on the main thread with the panel to show.
    init(debug: Bool, publish: @escaping @Sendable (TipsPanel?) -> Void) {
        let url = HookServer.directory.appendingPathComponent(TipsStore.fileName(debug: debug))
        store = TipsStore(url: url)
        self.publish = publish
        let calendar = calendar
        store.update { $0.startTracking(now: Date(), calendar: calendar) }
    }

    /// Writes a pending change now (quit).
    func flush() {
        queue.sync {}  // changes still on their way to the store
        store.flush()
    }

    // MARK: Inputs (main thread)

    /// The live sessions changed (from the board publish). Only a change of ids, folders,
    /// agents or X-rays does any work.
    func sessionsChanged(_ board: [AgentSession]) {
        let live: [TipSession] = board.compactMap { session in
            let agent: TipAgent? = switch session.agent {
            case "Claude Code": .claude
            case "Copilot CLI": .copilot
            default: nil
            }
            return agent.map { TipSession(id: session.id, agent: $0, cwd: session.cwd, xray: session.xray) }
        }
        let key = live.map { "\($0.id) \($0.agent.rawValue) \($0.cwd) \($0.xray?.total ?? -1)" }
        guard key != lastSessions else { return }
        lastSessions = key
        let ids = Set(live.map(\.id))
        let gone = lastIDs.subtracting(ids)
        lastIDs = ids
        if !gone.isEmpty {
            let pending = pending
            store.update { _ in for id in gone { pending.runs.forget(session: id) } }
            queue.async { [self] in for id in gone { dedupe.forget(session: id) } }
        }
        queue.async { [self] in
            sessions = live
            advice = advice.filter { ids.contains($0.key) }
            let change = watch.changes(live)
            for cwd in change.drop { copilot[cwd] = nil }
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            for cwd in change.measure {
                // Size only, never content; nil for a folder I2's checks refuse.
                autoreleasepool { copilot[cwd] = CopilotInstructions.measure(cwd: cwd, home: home) }
            }
            recompute()
        }
    }

    /// A cost read finished: today's cold replies and any `/skill` commands it found.
    func costRead(session: String, cwd: String, cold: [String: [ColdReply]], commands: [SkillCommand], xray: HarnessXRay?) {
        let calendar = calendar
        queue.async { [self] in
            let runs = commands.filter { dedupe.admit(session: session, skill: $0.name, at: $0.at, from: .slash) }
            if !runs.isEmpty {
                let pending = pending
                store.update { state in
                    for command in runs {
                        pending.runs.record(name: command.name, at: command.at, session: session, project: cwd, xray: xray,
                                            in: &state, calendar: calendar)
                    }
                }
            }
            ledger.record(session: session, project: cwd, replies: cold, now: Date(), calendar: calendar)
            recompute()
        }
    }

    /// A session's X-ray landed: count the skill runs held for it.
    func gotXRay(_ xray: HarnessXRay, session: String) {
        let calendar = calendar, pending = pending
        store.update { pending.runs.flush(session: session, xray: xray, in: &$0, calendar: calendar) }
        queue.async { [self] in recompute() }
    }

    /// The unused servers this session's earlier sessions show (`MCPAdvice.all`).
    func setAdvice(_ list: [MCPAdvice], session: String) {
        queue.async { [self] in
            advice[session] = list
            recompute()
        }
    }

    /// A tool call: a Skill run is counted, a call to an advised server drops that tip.
    func hook(skill: String?, tool: String?, session: String, cwd: String, xray: HarnessXRay?) {
        if let skill {
            let calendar = calendar, pending = pending, now = Date()
            queue.async { [self] in
                guard dedupe.admit(session: session, skill: skill, at: now, from: .hook) else { return }
                store.update { pending.runs.record(name: skill, at: now, session: session, project: cwd, xray: xray, in: &$0, calendar: calendar) }
                recompute()
            }
        }
        if let tool, tool.hasPrefix("mcp__") {
            let calendar = calendar, now = Date()
            queue.async { [self] in
                // Remembered in tips.json, so the tip stays off after a restart; only a server
                // the project's X-rays list is saved.
                let known = TipSources.mcpNames(sessions.filter { $0.cwd == cwd }
                                                + [TipSession(id: session, agent: .claude, cwd: cwd, xray: xray)])
                store.update { $0.recordCall(tool: tool, project: cwd, known: known, now: now, calendar: calendar) }
                // The server was used in this project: its tip goes for every session here.
                let here = Set(sessions.filter { $0.cwd == cwd }.map(\.id)).union([session])
                for id in here {
                    guard let list = advice[id] else { continue }
                    let kept = TipSources.dropAnswered(list, tool: tool)
                    if kept.count != list.count { advice[id] = kept }
                }
                // The saved call can drop a tip too; the publisher skips an unchanged panel.
                recompute()
            }
        }
    }

    func gotIt(_ tip: Tip) {
        let now = Date()
        store.update { TipRules.gotIt(tip, in: &$0, now: now) }
        queue.async { [self] in recompute() }
    }

    func turnOff(_ kind: TipKind) {
        store.update { TipRules.turnOff(kind, in: &$0) }
        queue.async { [self] in recompute() }
    }

    /// A session row was clicked: its project's skills.
    func select(session: String) {
        queue.async { [self] in
            guard selected != session else { return }
            selected = session
            recompute()
        }
    }

    #if DEBUG
    // MARK: Debug builds

    /// `_tip`: adds a fake tip made by the real builders, or clears fakes / resets the state.
    func debug(fake tip: Tip?, clear: Bool, reset: Bool, trackedDays: Int?) {
        let calendar = calendar
        if reset { store.update { $0 = TipsState(); $0.startTracking(now: Date(), calendar: calendar) } }
        if let days = trackedDays { store.update { $0.backdateTracking(days: days, now: Date(), calendar: calendar) } }
        queue.async { [self] in
            if clear || reset { fakes = [] }
            if let tip { fakes.removeAll { $0.id == tip.id }; fakes.append(tip) }
            recompute()
        }
    }
    #endif

    // MARK: Work (queue)

    /// The step line's font (the design system's `.sm` system font), made once.
    private static let stepFont = CTFontCreateUIFontForLanguage(.system, CGFloat(DesignTokens.TypeScale.sm), nil)

    /// Width in points of a step line as the row draws it (CoreText, safe off the main thread).
    private static func stepWidth(_ text: String) -> Double {
        guard let font = stepFont else { return Double(text.count) * 6 }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        return CTLineGetTypographicBounds(line, nil, nil, nil)
    }

    private func recompute() {
        dispatchPrecondition(condition: .onQueue(queue))
        let now = Date()
        // Read after every change queued before it: the store's queue is serial.
        let state = store.state
        let signals = TipSources.projects(sessions: sessions, ledger: ledger, copilot: copilot, advice: advice,
                                          state: state, now: now, calendar: calendar)
        var tips = TipSignals.tips(signals)
        // Skill tips from every project with a skill list; the rows from the shown one.
        var skills: SkillSection?
        let shown = TipSources.skillSource(sessions: sessions, selected: selected)
        for source in TipSources.skillSources(sessions: sessions) {
            let report = SkillStats.report(skills: source.skills, state: state, project: source.project, agent: .claude,
                                           now: now, calendar: calendar)
            tips += report.tips
            if source.session == shown?.session {
                skills = SkillSection.make(project: source.project, report: report, session: source.session)
            }
        }
        // A clicked session that isn't its project's biggest: its own rows (its tips came with the biggest).
        if skills == nil, let shown {
            let report = SkillStats.report(skills: shown.skills, state: state, project: shown.project, agent: .claude,
                                           now: now, calendar: calendar)
            skills = SkillSection.make(project: shown.project, report: report, session: shown.session)
        }
        tips += fakes.filter { fake in !tips.contains { $0.id == fake.id } }
        guard let panel = publisher.update(tips: tips, state: state, skills: skills, now: now, calendar: calendar,
                                           width: Self.stepWidth) else { return }
        let publish = publish
        DispatchQueue.main.async { publish(panel) }
    }
}
