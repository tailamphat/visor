import Darwin
import Foundation

/// What tips.json holds: Got it dates by tip id, kinds turned off, the day each
/// project and kind was last seen, skill runs per project by day, and the last day
/// each listed MCP server was called per project. Only kinds,
/// dates, cwd paths and skill or server names, never prompt text. Changed only
/// through `TipRules` and `recordRun`, which apply the same rules as a load.
public struct TipsState: Codable, Equatable, Sendable {
    public static let maxProjects = 100
    public static let maxSkills = 200
    /// MCP servers remembered per project.
    public static let maxServers = 100
    /// One skill's runs on one day are counted up to this, so no sum can overflow.
    public static let maxRunsPerDay = 100_000
    /// Got its and seen marks kept at most (each a few dozen bytes).
    static let maxMarks = 1000
    /// Days of skill runs kept, today included.
    public static let runDays = 30

    /// Tip id -> when Got it was pressed.
    public internal(set) var dismissed: [String: Date] = [:]
    public internal(set) var off: Set<TipKind> = []
    /// "project|kind" -> the day ("yyyy-MM-dd") the list last showed it.
    public internal(set) var seen: [String: String] = [:]
    /// Project -> skill -> day -> runs.
    public internal(set) var runs: [String: [String: [String: Int]]] = [:]
    /// Project -> MCP server (as Claude Code names it in tool names) -> the last day it was
    /// called there. An unused-server tip stays off while its server has a day here.
    public internal(set) var mcpCalls: [String: [String: String]] = [:]
    /// The first day runs were counted ("yyyy-MM-dd"): "no runs in 30 days" only means
    /// something once 30 days have been watched.
    public internal(set) var since: String?

    public init() {}

    enum CodingKeys: String, CodingKey { case dismissed, off, seen, runs, since, mcpCalls }

    /// Each field on its own, so one bad field (or an unknown kind) doesn't lose the rest;
    /// everything then goes through the same checks as a live update.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dismissed = ((try? c.decodeIfPresent([String: Date].self, forKey: .dismissed)) ?? nil) ?? [:]
        let kinds = ((try? c.decodeIfPresent([String].self, forKey: .off)) ?? nil) ?? []
        off = Set(kinds.compactMap(TipKind.init(rawValue:)))
        seen = ((try? c.decodeIfPresent([String: String].self, forKey: .seen)) ?? nil) ?? [:]
        runs = ((try? c.decodeIfPresent([String: [String: [String: Int]]].self, forKey: .runs)) ?? nil) ?? [:]
        since = (try? c.decodeIfPresent(String.self, forKey: .since)) ?? nil
        mcpCalls = ((try? c.decodeIfPresent([String: [String: String]].self, forKey: .mcpCalls)) ?? nil) ?? [:]
        sanitize(now: nil, calendar: nil)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(dismissed, forKey: .dismissed)
        try c.encode(off.map(\.rawValue).sorted(), forKey: .off)
        try c.encode(seen, forKey: .seen)
        try c.encode(runs, forKey: .runs)
        try c.encodeIfPresent(since, forKey: .since)
        try c.encode(mcpCalls, forKey: .mcpCalls)
    }

    /// Counts one run of `skill` in `project` today. Only names the caller discovered
    /// (`known`: the session's skill listing) that are plain identifiers are counted;
    /// past the caps the least recently run project or skill is dropped.
    public mutating func recordRun(skill: String, project: String, known: Set<String>, now: Date, calendar: Calendar) {
        guard known.contains(skill), TipKey.isName(skill), TipKey.isProject(project) else { return }
        let day = TipDay.key(now, calendar: calendar)
        if runs[project] == nil, runs.count >= Self.maxProjects, let oldest = Self.leastRecent(runs.mapValues(Self.lastDay)) {
            runs[oldest] = nil
        }
        var skills = runs[project] ?? [:]
        if skills[skill] == nil, skills.count >= Self.maxSkills, let oldest = Self.leastRecent(skills.mapValues { $0.keys.max() ?? "" }) {
            skills[oldest] = nil
        }
        let count = skills[skill]?[day] ?? 0
        skills[skill, default: [:]][day] = min(Self.maxRunsPerDay, max(0, count) + 1)
        runs[project] = skills
    }

    /// Notes today as the last call of the server in `tool` (`mcp__<server>__<tool>`) in
    /// `project`. Only a server the caller discovered (`known`: the project's X-ray server
    /// names, `TipSources.mcpNames`) that is a plain identifier is kept, under its known
    /// spelling; past the caps the least recently called project or server is dropped.
    public mutating func recordCall(tool: String, project: String, known: Set<String>, now: Date, calendar: Calendar) {
        guard let called = XRayScanner.server(ofTool: tool), TipKey.isProject(project),
              let server = known.sorted().first(where: { XRayScanner.key($0) == XRayScanner.key(called) }),
              TipKey.isName(server) else { return }
        let day = TipDay.key(now, calendar: calendar)
        if mcpCalls[project] == nil, mcpCalls.count >= Self.maxProjects,
           let oldest = Self.leastRecent(mcpCalls.mapValues { $0.values.max() ?? "" }) {
            mcpCalls[oldest] = nil
        }
        var servers = mcpCalls[project] ?? [:]
        if servers[server] == nil, servers.count >= Self.maxServers, let oldest = Self.leastRecent(servers) {
            servers[oldest] = nil
        }
        servers[server] = max(servers[server] ?? day, day)
        mcpCalls[project] = servers
    }

    /// The servers called in `project` within the last `runDays` local days.
    public func calledServers(project: String, now: Date, calendar: Calendar) -> Set<String> {
        let first = Self.firstKeptDay(now: now, calendar: calendar)
        return Set((mcpCalls[project] ?? [:]).filter { $0.value >= first }.keys)
    }

    static func firstKeptDay(now: Date, calendar: Calendar) -> String {
        let start = calendar.startOfDay(for: now)
        return TipDay.key(calendar.date(byAdding: .day, value: -(runDays - 1), to: start) ?? start, calendar: calendar)
    }

    /// Marks today as the first counted day, once; later calls change nothing.
    public mutating func startTracking(now: Date, calendar: Calendar) {
        if since == nil { since = TipDay.key(now, calendar: calendar) }
    }

    /// Runs of `skill` in the kept days, in one project or (nil) all of them.
    public func runs(skill: String, project: String?) -> Int {
        let projects = project.map { [runs[$0] ?? [:]] } ?? Array(runs.values)
        var total = 0
        for skills in projects {
            for count in skills[skill]?.values ?? [:].values {
                let (sum, overflow) = total.addingReportingOverflow(min(max(0, count), Self.maxRunsPerDay))
                total = overflow ? Int.max : sum
            }
        }
        return total
    }

    /// Keeps the last `runDays` local days of runs and MCP calls and drops what's left empty.
    public mutating func trim(now: Date, calendar: Calendar) {
        let first = Self.firstKeptDay(now: now, calendar: calendar)
        mcpCalls = mcpCalls.compactMapValues { servers in
            let recent = servers.filter { $0.value >= first }
            return recent.isEmpty ? nil : recent
        }
        runs = runs.compactMapValues { skills in
            let kept = skills.compactMapValues { days in
                let recent = days.filter { $0.key >= first }
                return recent.isEmpty ? nil : recent
            }
            return kept.isEmpty ? nil : kept
        }
    }

    /// Applies the name, key, count and size rules. With a clock, it also drops Got its
    /// dated more than a day ahead and days after tomorrow (a clock that ran ahead, or a
    /// file that isn't ours); tomorrow is allowed for a time zone change.
    mutating func sanitize(now: Date?, calendar: Calendar?) {
        var latestDay = "9999-12-31"
        var latestDate = Date.distantFuture
        var today = latestDay
        if let now, let calendar {
            latestDate = now.addingTimeInterval(TipRules.clockSlack)
            latestDay = TipDay.key(calendar.date(byAdding: .day, value: 1, to: now) ?? now, calendar: calendar)
            today = TipDay.key(now, calendar: calendar)
        }
        if let day = since, !TipDay.isKey(day) || day > today { since = nil }
        dismissed = Self.newest(dismissed.filter {
            TipKey.isID($0.key) && $0.value.timeIntervalSince1970.isFinite && $0.value <= latestDate
        })
        seen = Self.newest(seen.filter { TipKey.isGroup($0.key) && TipDay.isKey($0.value) && $0.value <= latestDay })
        var clean: [String: [String: [String: Int]]] = [:]
        for (project, skills) in runs where TipKey.isProject(project) {
            var kept: [String: [String: Int]] = [:]
            for (skill, days) in skills where TipKey.isName(skill) {
                var good: [String: Int] = [:]
                for (day, count) in days where TipDay.isKey(day) && day <= latestDay && count > 0 {
                    good[day] = min(count, Self.maxRunsPerDay)
                }
                if !good.isEmpty { kept[skill] = good }
            }
            if kept.count > Self.maxSkills {
                kept = Dictionary(uniqueKeysWithValues: Self.mostRecent(kept.mapValues { $0.keys.max() ?? "" }, Self.maxSkills).map { ($0, kept[$0]!) })
            }
            if !kept.isEmpty { clean[project] = kept }
        }
        if clean.count > Self.maxProjects {
            clean = Dictionary(uniqueKeysWithValues: Self.mostRecent(clean.mapValues(Self.lastDay), Self.maxProjects).map { ($0, clean[$0]!) })
        }
        runs = clean
        var calls: [String: [String: String]] = [:]
        for (project, servers) in mcpCalls where TipKey.isProject(project) {
            var kept = servers.filter { TipKey.isName($0.key) && TipDay.isKey($0.value) && $0.value <= latestDay }
            if kept.count > Self.maxServers {
                kept = Dictionary(uniqueKeysWithValues: Self.mostRecent(kept, Self.maxServers).map { ($0, kept[$0]!) })
            }
            if !kept.isEmpty { calls[project] = kept }
        }
        if calls.count > Self.maxProjects {
            calls = Dictionary(uniqueKeysWithValues: Self.mostRecent(calls.mapValues { $0.values.max() ?? "" }, Self.maxProjects)
                .map { ($0, calls[$0]!) })
        }
        mcpCalls = calls
    }

    private static func lastDay(_ skills: [String: [String: Int]]) -> String {
        skills.values.compactMap { $0.keys.max() }.max() ?? ""
    }

    /// The key with the oldest value (ties: the greatest key), to drop.
    private static func leastRecent(_ last: [String: String]) -> String? {
        last.min { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }?.key
    }

    /// The `limit` keys with the newest values (ties: the smallest keys).
    private static func mostRecent(_ last: [String: String], _ limit: Int) -> [String] {
        last.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(limit).map(\.key)
    }

    /// At most `maxMarks` marks, the newest kept.
    private static func newest<V: Comparable>(_ marks: [String: V]) -> [String: V] {
        guard marks.count > maxMarks else { return marks }
        let kept = marks.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(maxMarks)
        return Dictionary(uniqueKeysWithValues: kept.map { ($0.key, $0.value) })
    }
}

/// tips.json: loaded once on its own queue, changed with `update`, written at most
/// once per `delay` after a change (a 0600 temp file renamed over it), off the
/// caller's thread. No timers: nothing runs unless something changed.
public final class TipsStore: @unchecked Sendable {
    /// Debug builds keep their own file, like sessions-debug.json.
    public static func fileName(debug: Bool) -> String { debug ? "tips-debug.json" : "tips.json" }

    /// A few KB in practice; anything far larger isn't ours and is ignored.
    static let maxFileSize = 256_000

    private static let queueKey = DispatchSpecificKey<Bool>()
    /// True while running on a TipsStore's queue (tests check writes happen there).
    public static var isOnStoreQueue: Bool { DispatchQueue.getSpecific(key: queueKey) == true }

    private let url: URL
    private let delay: TimeInterval
    private let clock: @Sendable () -> Date
    private let calendar: Calendar
    private let queue = DispatchQueue(label: "visor.tips", qos: .utility)
    private var current = TipsState()
    private var pending = false
    private var writeHook: (() -> Void)?

    /// Called after each write, on the store's queue (tests).
    public var onWrite: (() -> Void)? {
        get { queue.sync { writeHook } }
        set { queue.sync { writeHook = newValue } }
    }

    /// `calendar` follows the Mac's time zone as it changes, unless one is passed.
    public init(url: URL, delay: TimeInterval = 1, now: @escaping @Sendable () -> Date = { Date() },
                calendar: Calendar = .autoupdatingCurrent) {
        (self.url, self.delay, self.clock, self.calendar) = (url, delay, now, calendar)
        queue.setSpecific(key: Self.queueKey, value: true)
        queue.async { [self] in current = Self.load(url, now: clock(), calendar: calendar) }
    }

    /// The saved state, or empty when the file is missing, unreadable, too large, not a
    /// regular file (a link, a pipe, a device) or not ours. Never deletes or moves it.
    public static func load(_ url: URL, now: Date = Date(), calendar: Calendar = .autoupdatingCurrent) -> TipsState {
        guard let data = readSmallFile(url.path), var state = try? JSONDecoder().decode(TipsState.self, from: data) else {
            return TipsState()
        }
        state.sanitize(now: now, calendar: calendar)
        return state
    }

    /// Opens without following links and without blocking, then reads at most
    /// `maxFileSize` bytes from that same descriptor, only if it is a regular file.
    static func readSmallFile(_ path: String) -> Data? {
        let fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              info.st_size > 0, info.st_size <= off_t(maxFileSize) else { return nil }
        var data = Data(count: maxFileSize + 1)
        var total = 0
        let ok = data.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) -> Bool in
            guard let base = buffer.baseAddress else { return false }
            while total <= maxFileSize {
                let n = read(fd, base + total, maxFileSize + 1 - total)
                if n == 0 { return true }
                if n < 0 {
                    if errno == EINTR { continue }
                    return false
                }
                total += n
            }
            return false
        }
        guard ok, total > 0, total <= maxFileSize else { return nil }
        return data.prefix(total)
    }

    public var state: TipsState { queue.sync { current } }

    public func update(_ change: @escaping @Sendable (inout TipsState) -> Void) {
        queue.async { [self] in
            change(&current)
            guard !pending else { return }
            pending = true
            queue.asyncAfter(deadline: .now() + delay) { [self] in writeIfPending() }
        }
    }

    /// Writes a pending change now and waits for it (quit, tests).
    public func flush() {
        let done = DispatchSemaphore(value: 0)
        queue.async { [self] in
            writeIfPending()
            done.signal()
        }
        done.wait()
    }

    private func writeIfPending() {
        guard pending else { return }
        pending = false
        let now = clock()
        current.trim(now: now, calendar: calendar)
        TipRules.prune(&current, now: now, calendar: calendar)
        current.sanitize(now: now, calendar: calendar)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(current) else { return }
        Self.write(data, to: url)
        writeHook?()
    }

    /// A 0600 temp file beside the target, renamed over it; the folder is made 0700.
    static func write(_ data: Data, to url: URL) {
        let folder = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        let temp = folder.appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString).tmp").path
        let fd = open(temp, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { return }
        let written = data.withUnsafeBytes { buffer -> Bool in
            guard let base = buffer.baseAddress else { return buffer.isEmpty }
            var offset = 0
            while offset < buffer.count {
                let n = Darwin.write(fd, base + offset, buffer.count - offset)
                if n < 0 { if errno == EINTR { continue }; return false }
                offset += n
            }
            return true
        }
        close(fd)
        if !written || rename(temp, url.path) != 0 { unlink(temp) }
    }
}
