import Darwin
import Foundation

/// One reply that started with a cold cache. `id` hashes the response id (in memory only),
/// so the same reply copied into a forked transcript counts once.
public struct ColdReply: Hashable, Sendable {
    public var id: Int
    /// Cache-write tokens.
    public var tokens: Int
    public var at: Date
    /// It came after a 1 h cache ran out (else 5 min).
    public var longWindow: Bool

    public init(id: Int, tokens: Int, at: Date, longWindow: Bool) {
        (self.id, self.tokens, self.at, self.longWindow) = (id, tokens, at, longWindow)
    }
}

/// Cold cache restarts of one session (or one project) on one local day.
public struct ColdTally: Equatable, Sendable {
    /// A cold restart rewrites at least this much cache.
    public static let minWrite = 50_000

    public var restarts = 0
    /// Cache-write tokens of those replies.
    public var tokens = 0
    /// The latest restart came after a 1 h cache ran out (else 5 min).
    public var longWindow = false

    public init(restarts: Int = 0, tokens: Int = 0, longWindow: Bool = false) {
        (self.restarts, self.tokens, self.longWindow) = (restarts, tokens, longWindow)
    }

    /// Distinct replies by id; the window is the latest reply's.
    public init(_ replies: [ColdReply]) {
        var byID: [Int: ColdReply] = [:]
        for reply in replies { byID[reply.id] = reply }
        restarts = byID.count
        tokens = byID.values.reduce(0) { $0 + $1.tokens }
        longWindow = byID.values.max { ($0.at, $0.id) < ($1.at, $1.id) }?.longWindow ?? false
    }
}

/// Today's cold restarts per project, from its sessions' replies, kept after a session
/// ends (in memory only). Each `record` replaces everything known of that session, and
/// only today is kept. Not thread-safe: use it from one queue.
public struct ColdRestartLedger: Equatable, Sendable {
    private struct Entry: Equatable, Sendable { var project: String; var replies: [ColdReply] }
    private var day = ""
    private var sessions: [String: Entry] = [:]

    public init() {}

    public var isEmpty: Bool { sessions.isEmpty }

    /// The session's replies by day (`SessionCostReader.coldReplies`), under its current project.
    public mutating func record(session: String, project: String, replies: [String: [ColdReply]], now: Date, calendar: Calendar) {
        prune(now: now, calendar: calendar)
        sessions[session] = nil
        if let today = replies[day], !today.isEmpty { sessions[session] = Entry(project: project, replies: today) }
    }

    /// Nil when the project had no cold restart today. A reply seen in two sessions counts once.
    public func today(project: String, now: Date, calendar: Calendar) -> ColdTally? {
        guard day == TipDay.key(now, calendar: calendar) else { return nil }
        let replies = sessions.values.filter { $0.project == project }.flatMap(\.replies)
        return replies.isEmpty ? nil : ColdTally(replies)
    }

    /// Drops everything recorded before today.
    public mutating func prune(now: Date, calendar: Calendar) {
        let today = TipDay.key(now, calendar: calendar)
        if day != today { (day, sessions) = (today, [:]) }
    }
}

/// The size of a project's Copilot instruction files: those loaded for every request,
/// and the path-scoped ones (`*.instructions.md`, loaded only for matching files).
public struct CopilotInstructionSize: Equatable, Sendable {
    public var bytes: Int
    public var files: Int
    public var scopedBytes: Int
    public var scopedFiles: Int

    public init(bytes: Int, files: Int, scopedBytes: Int = 0, scopedFiles: Int = 0) {
        (self.bytes, self.files, self.scopedBytes, self.scopedFiles) = (bytes, files, scopedBytes, scopedFiles)
    }
}

/// Sizes the instruction files Copilot loads for a project (`ToolFacts`), from file
/// attributes only: no file is ever opened. Called by the app when it asks, never on a
/// timer, and never on the main thread: a stat can block on a network or iCloud folder.
public enum CopilotInstructions {
    /// Entries of `.github/instructions` looked at, at most.
    public static let maxEntries = 64

    /// Nil on the main thread, and unless `cwd` is a plain absolute path with no "." or ".."
    /// parts, inside `home` both as given and resolved, on home's volume, and not in a folder
    /// macOS guards (Desktop, Documents, Downloads, iCloud, in any case). Links, pipes and
    /// linked folders are skipped. Glob entries are the path-scoped files.
    public static func measure(cwd: String, home: String) -> CopilotInstructionSize? {
        guard !Thread.isMainThread, TipKey.isProject(cwd),
              !cwd.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }),
              MCPConfig.projectFolders([cwd], home: home).count == 1,
              // Before any stat: the volume may be case-insensitive.
              MCPConfig.projectFolders([cwd.lowercased()], home: home.lowercased()).count == 1,
              let realCwd = realPath(cwd), let realHome = realPath(home),
              MCPConfig.projectFolders([realCwd], home: realHome).count == 1,
              isDirectory(realCwd), let device = device(realCwd), device == self.device(realHome) else { return nil }
        var size = CopilotInstructionSize(bytes: 0, files: 0)
        for entry in ToolFacts.list(.copilot, .instructionFiles) {
            let parts = entry.split(separator: "/").map(String.init)
            guard let last = parts.last else { continue }
            var folder = realCwd
            // Every folder on the way must be a real folder, not a link.
            guard parts.dropLast().allSatisfy({ folder += "/" + $0; return isDirectory(folder) }) else { continue }
            if let star = last.firstIndex(of: "*") {
                let prefix = String(last[..<star]), suffix = String(last[last.index(after: star)...])
                for name in names(in: folder) where name.hasPrefix(prefix) && name.hasSuffix(suffix)
                    && name.count > prefix.count + suffix.count {
                    if let bytes = regularSize(folder + "/" + name) { size.scopedBytes += bytes; size.scopedFiles += 1 }
                }
            } else if let bytes = regularSize(folder + "/" + last) {
                size.bytes += bytes
                size.files += 1
            }
        }
        return size
    }

    /// The folder's first `maxEntries` names, read one at a time and no further.
    private static func names(in folder: String) -> [String] {
        guard let dir = opendir(folder) else { return [] }
        defer { closedir(dir) }
        var names: [String] = []
        while names.count < maxEntries, let entry = readdir(dir) {
            let name = withUnsafeBytes(of: entry.pointee.d_name) { raw in
                String(decoding: raw.prefix(Int(entry.pointee.d_namlen)), as: UTF8.self)
            }
            if name != "." && name != ".." { names.append(name) }
        }
        return names
    }

    private static func regularSize(_ path: String) -> Int? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              attributes[.type] as? FileAttributeType == .typeRegular else { return nil }
        return (attributes[.size] as? NSNumber)?.intValue ?? 0
    }

    /// A real folder: `attributesOfItem` doesn't follow links.
    private static func isDirectory(_ path: String) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: path))?[.type] as? FileAttributeType == .typeDirectory
    }

    private static func device(_ path: String) -> Int? {
        ((try? FileManager.default.attributesOfItem(atPath: path))?[.systemNumber] as? NSNumber)?.intValue
    }

    private static func realPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}

/// What Visor has measured about one project (the session cwd) for T1-T3.
public struct ProjectSignals: Equatable, Sendable {
    public var project: String
    /// Today's cold restarts (`ColdRestartLedger.today`).
    public var cold: ColdTally?
    /// The newest Claude Code X-ray of the project.
    public var claudeXRay: HarnessXRay?
    /// Copilot's instruction files, when a Copilot session ran here.
    public var copilotInstructions: CopilotInstructionSize?
    /// Claude servers listed but not called (`MCPAdvice.all`).
    public var mcpAdvice: [MCPAdvice] = []
    /// Server names every live Claude X-ray of the project lists (`TipSources.mcpNames`).
    public var mcpKnown: Set<String> = []

    public init(project: String) {
        self.project = project
    }
}

/// Turns measured signals into the current T1-T3 tips. Pure; `TipRules` then decides
/// what shows and counts.
public enum TipSignals {
    public static let minColdRestarts = 3
    /// Visor's own thresholds, not documented limits.
    public static let claudeInstructionTokens = 8_000
    public static let copilotInstructionBytes = 32_768

    /// Tips ordered by project, kind, agent and subject, so the same signals give the same array.
    public static func tips(_ projects: [ProjectSignals]) -> [Tip] {
        var out: [Tip] = []
        for signals in projects {
            let project = signals.project
            if let cold = signals.cold, cold.restarts >= minColdRestarts {
                let window = ToolFacts.seconds(.claude, cold.longWindow ? .cacheWindowLong : .cacheWindowDefault)
                    ?? (cold.longWindow ? 3600 : 300)
                out += [Tip.coldCache(agent: .claude, project: project, restarts: cold.restarts,
                                      rewrittenTokens: cold.tokens / cold.restarts, windowMinutes: Int(window) / 60)].compactMap { $0 }
            }
            if let xray = signals.claudeXRay, xray.instructionTokens > claudeInstructionTokens {
                out += [Tip.heavyInstructions(agent: .claude, project: project, tokens: xray.instructionTokens,
                                              files: xray.instructions.count)].compactMap { $0 }
            }
            if let copilot = signals.copilotInstructions, copilot.bytes > copilotInstructionBytes {
                out += [Tip.heavyInstructions(agent: .copilot, project: project, tokens: HarnessXRay.estimate(bytes: copilot.bytes),
                                              files: copilot.files)].compactMap { $0 }
            }
            if signals.claudeXRay != nil || !signals.mcpKnown.isEmpty {
                // The names the project's X-rays discovered, as Claude Code writes them in tool names.
                let known = Set(signals.claudeXRay?.mcp.map { MCPTool.sanitised($0.name) } ?? []).union(signals.mcpKnown)
                // Two servers can sanitise to one name: keep the larger, so the tip id is unique.
                var byName: [String: MCPAdvice] = [:]
                for advice in signals.mcpAdvice {
                    let name = MCPTool.sanitised(advice.server)
                    if let kept = byName[name], (kept.tokens, kept.server) >= (advice.tokens, advice.server) { continue }
                    byName[name] = advice
                }
                for (name, advice) in byName {
                    out += [Tip.unusedMCP(agent: .claude, project: project, server: name,
                                          tokens: advice.tokens, sessions: advice.notCalled, known: known)].compactMap { $0 }
                }
            }
        }
        let order = Dictionary(uniqueKeysWithValues: TipKind.allCases.enumerated().map { ($0.element, $0.offset) })
        let agents = Dictionary(uniqueKeysWithValues: TipAgent.allCases.enumerated().map { ($0.element, $0.offset) })
        return out.sorted {
            ($0.project, order[$0.kind]!, agents[$0.agent]!, $0.subject ?? "")
                < ($1.project, order[$1.kind]!, agents[$1.agent]!, $1.subject ?? "")
        }
    }
}

/// Hands on the tips only when they changed, so the model is written only then.
public struct TipFeed: Equatable, Sendable {
    private var last: [Tip]?

    public init() {}

    /// The tips when they differ from the last ones, else nil.
    public mutating func update(_ tips: [Tip]) -> [Tip]? {
        guard tips != last else { return nil }
        last = tips
        return tips
    }
}
