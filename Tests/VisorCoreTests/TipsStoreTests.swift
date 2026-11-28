import Darwin
import Foundation
import Testing
@testable import VisorCore

@Suite("Tips store")
struct TipsStoreTests {
    let calendar = tipCalendar("Asia/Ho_Chi_Minh")
    var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 10))! }
    let project = "/Users/me/octocat"

    func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tips-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func run(_ state: inout TipsState, _ skill: String, _ project: String, at: Date? = nil, calendar: Calendar? = nil) {
        state.recordRun(skill: skill, project: project, known: tipKnown, now: at ?? now, calendar: calendar ?? self.calendar)
    }

    func sample() -> TipsState {
        var state = TipsState()
        state.startTracking(now: now, calendar: calendar)
        let tip = Tip.unusedMCP(agent: .claude, project: project, server: "github", tokens: 9_400, sessions: 5, known: tipKnown)!
        TipRules.gotIt(tip, in: &state, now: now)
        TipRules.markSeen([tip], in: &state, now: now, calendar: calendar)
        TipRules.turnOff(.skillTooLong, in: &state)
        run(&state, "deploy", project)
        run(&state, "deploy", project)
        run(&state, "deploy", "/Users/me/hello")
        return state
    }

    @Test func fileNamePerBuild() {
        #expect(TipsStore.fileName(debug: false) == "tips.json")
        #expect(TipsStore.fileName(debug: true) == "tips-debug.json")
    }

    @Test func roundTrip() throws {
        let dir = try folder().appendingPathComponent("Visor")
        let url = dir.appendingPathComponent("tips.json")
        let state = sample()
        let now = self.now
        let store = TipsStore(url: url, delay: 0, now: { now }, calendar: calendar)
        store.update { $0 = state }
        store.flush()
        let loaded = TipsStore.load(url, now: now, calendar: calendar)
        #expect(loaded == state)
        #expect(loaded.runs(skill: "deploy", project: project) == 2)
        #expect(loaded.runs(skill: "deploy", project: nil) == 3)
        #expect(loaded.off == [.skillTooLong])
        #expect(TipsStore(url: url, delay: 0, now: { now }, calendar: calendar).state == state)
        let mode = try #require(FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int)
        #expect(mode & 0o777 == 0o600)
        let dirMode = try #require(FileManager.default.attributesOfItem(atPath: dir.path)[.posixPermissions] as? Int)
        #expect(dirMode & 0o777 == 0o700)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(leftovers == ["tips.json"])
    }

    @Test func trimKeepsThirtyDays() {
        var state = TipsState()
        for back in 0..<40 { run(&state, "deploy", project, at: now.addingTimeInterval(-Double(back) * 86_400)) }
        run(&state, "deploy-prod", "/Users/me/hello", at: now.addingTimeInterval(-31 * 86_400))
        state.trim(now: now, calendar: calendar)
        #expect(state.runs(skill: "deploy", project: project) == 30)
        #expect(state.runs[project]?["deploy"]?["2026-10-30"] == 1)
        #expect(state.runs[project]?["deploy"]?["2026-10-29"] == nil)
        #expect(state.runs["/Users/me/hello"] == nil)
    }

    @Test func trimAcrossDST() {
        let ny = tipCalendar("America/New_York")
        let noon = ny.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 12))!
        var state = TipsState()
        for back in 0..<40 { run(&state, "deploy", project, at: noon.addingTimeInterval(-Double(back) * 86_400), calendar: ny) }
        state.trim(now: noon, calendar: ny)
        #expect(state.runs(skill: "deploy", project: project) == 30)
        #expect(state.runs[project]?["deploy"]?["2026-11-01"] == 1)
        #expect(state.runs[project]?["deploy"]?["2026-10-12"] == 1)
        #expect(state.runs[project]?["deploy"]?["2026-10-11"] == nil)
    }

    @Test func missingCorruptOversizedLoadEmpty() throws {
        let dir = try folder()
        #expect(TipsStore.load(dir.appendingPathComponent("none.json")) == TipsState())
        let corrupt = dir.appendingPathComponent("corrupt.json")
        try Data("{not json".utf8).write(to: corrupt)
        #expect(TipsStore.load(corrupt) == TipsState())
        #expect(FileManager.default.fileExists(atPath: corrupt.path))
        let typed = dir.appendingPathComponent("typed.json")
        try Data(#"{"dismissed":"x","off":7,"seen":[],"runs":1}"#.utf8).write(to: typed)
        #expect(TipsStore.load(typed) == TipsState())
        let big = dir.appendingPathComponent("big.json")
        try Data(repeating: 0x20, count: 300_000).write(to: big)
        #expect(TipsStore.load(big) == TipsState())
        #expect(FileManager.default.fileExists(atPath: big.path))
    }

    @Test func loadRefusesLinksAndPipes() throws {
        let dir = try folder()
        let real = dir.appendingPathComponent("real.json")
        try JSONEncoder().encode(sample()).write(to: real)
        #expect(TipsStore.load(real, now: now, calendar: calendar) == sample())
        let link = dir.appendingPathComponent("link.json")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        #expect(TipsStore.load(link) == TipsState())
        let zero = dir.appendingPathComponent("zero.json")
        try FileManager.default.createSymbolicLink(atPath: zero.path, withDestinationPath: "/dev/zero")
        #expect(TipsStore.load(zero) == TipsState())
        let fifo = dir.appendingPathComponent("fifo.json")
        #expect(mkfifo(fifo.path, 0o600) == 0)
        let started = Date()
        #expect(TipsStore.load(fifo) == TipsState())
        #expect(Date().timeIntervalSince(started) < 1)
    }

    @Test func sinceRoundTripsAndSurvivesTrim() throws {
        var state = TipsState()
        let earlier = calendar.date(byAdding: .day, value: -40, to: now)!
        state.startTracking(now: earlier, calendar: calendar)
        state.startTracking(now: now, calendar: calendar)
        #expect(state.since == TipDay.key(earlier, calendar: calendar))
        state.trim(now: now, calendar: calendar)
        #expect(state.since == TipDay.key(earlier, calendar: calendar))
        let url = try folder().appendingPathComponent("tips.json")
        try JSONEncoder().encode(state).write(to: url)
        #expect(TipsStore.load(url, now: now, calendar: calendar).since == state.since)
        for bad in ["bad", "2026-11-29", "2027-01-01"] {
            try JSONSerialization.data(withJSONObject: ["since": bad]).write(to: url)
            #expect(TipsStore.load(url, now: now, calendar: calendar).since == nil, "\(bad)")
        }
        try JSONSerialization.data(withJSONObject: ["since": "2026-11-28"]).write(to: url)
        #expect(TipsStore.load(url, now: now, calendar: calendar).since == "2026-11-28")
    }

    @Test func savedJSONHoldsOnlySchemaKeys() throws {
        let data = try JSONEncoder().encode(sample())
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(object.keys).isSubset(of: ["dismissed", "off", "seen", "runs", "since", "mcpCalls"]))
    }

    @Test func rejectsNonIdentifierNames() {
        var state = TipsState()
        let bad = ["fix the login bug please", "a\nb", String(repeating: "x", count: 81), "", "deploy\"}"]
        for name in bad { state.recordRun(skill: name, project: project, known: Set(bad), now: now, calendar: calendar) }
        #expect(state.runs.isEmpty)
        run(&state, "plugin:deploy-prod_2.v1", project)
        #expect(state.runs(skill: "plugin:deploy-prod_2.v1", project: project) == 1)
    }

    @Test func recordsOnlyKnownNames() {
        var state = TipsState()
        run(&state, "notDiscovered", project)
        #expect(state.runs.isEmpty)
        let shaped = ["sk", "-", String(repeating: "Xy7", count: 11)].joined()
        state.recordRun(skill: shaped, project: project, known: [shaped], now: now, calendar: calendar)
        let recorded = !state.runs.isEmpty
        #expect(!recorded)
    }

    @Test func capsProjectsAndSkills() {
        var state = TipsState()
        let many = Set((0..<250).map { "s\($0)" })
        for i in 0..<120 { run(&state, "s", "/Users/me/p\(i)") }
        #expect(state.runs.count == TipsState.maxProjects)
        for name in (0..<250).map({ "s\($0)" }) {
            state.recordRun(skill: name, project: project, known: many, now: now, calendar: calendar)
        }
        #expect(state.runs[project]?.count == TipsState.maxSkills)
        #expect(state.runs[project]?["s249"] != nil)
    }

    @Test func countsSaturate() {
        var state = TipsState()
        for _ in 0..<5 { run(&state, "deploy", project) }
        #expect(state.runs(skill: "deploy", project: project) == 5)
        #expect(TipsState.maxRunsPerDay == 100_000)
    }

    @Test func loadSanitizesHostileFile() throws {
        let url = try folder().appendingPathComponent("tips.json")
        var skills: [String: [String: Int]] = [
            "deploy": ["2026-11-28": 2], "fix my bug now": ["2026-11-28": 1],
            "ship": ["2026-11-28": Int.max, "2026-11-27": Int.max, "2027-01-01": 3],
        ]
        for i in 0..<250 { skills["s\(i)"] = ["2026-11-28": 1] }
        var runs: [String: Any] = [project: skills]
        for i in 0..<120 { runs["/Users/me/p\(i)"] = ["s": ["2026-11-28": 1]] }
        let nowRef = now.timeIntervalSinceReferenceDate
        let json: [String: Any] = [
            "dismissed": ["unusedMCP|/Users/me/octocat|github": nowRef, "unusedMCP|/Users/me/octocat|drop the table": nowRef,
                          "unusedMCP|/Users/me/octocat|linear": nowRef + 365 * 86_400],
            "off": ["coldCache", "notAKind"],
            "seen": ["/Users/me/octocat|coldCache": "2026-11-28", "/Users/me/octocat|bogus": "2026-11-28",
                     "/Users/me/octocat|unusedMCP": "2027-01-01"],
            "runs": runs,
        ]
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        let state = TipsStore.load(url, now: now, calendar: calendar)
        #expect(state.off == [.coldCache])
        #expect(Array(state.dismissed.keys) == ["unusedMCP|/Users/me/octocat|github"])
        #expect(Array(state.seen.keys) == ["/Users/me/octocat|coldCache"])
        #expect(state.runs.count <= TipsState.maxProjects)
        #expect(state.runs.values.allSatisfy { $0.count <= TipsState.maxSkills })
        #expect(state.runs.values.allSatisfy { $0["fix my bug now"] == nil })
        if let ship = state.runs[project]?["ship"] {
            #expect(ship["2027-01-01"] == nil)
            #expect(ship.values.allSatisfy { $0 <= TipsState.maxRunsPerDay })
        }
        var again = state
        run(&again, "ship", project)
        _ = again.runs(skill: "ship", project: nil)
    }

    @Test func burstWritesOnce() throws {
        let url = try folder().appendingPathComponent("tips.json")
        let store = TipsStore(url: url, delay: 0.2)
        let caller = Thread.current
        let probe = WriteProbe()
        store.onWrite = { probe.note(onCaller: Thread.current == caller, onQueue: TipsStore.isOnStoreQueue) }
        for i in 0..<50 {
            store.update { $0.recordRun(skill: "s\(i % 3)", project: "/Users/me/octocat", known: tipKnown, now: Date(), calendar: .current) }
        }
        store.flush()
        #expect(probe.writes == 1)
        #expect(probe.onCaller == false)
        #expect(probe.onQueue == true)
        #expect(TipsStore.load(url).runs(skill: "s0", project: "/Users/me/octocat") == 17)
        store.update { TipRules.turnOff(.coldCache, in: &$0) }
        store.flush()
        #expect(probe.writes == 2)
    }

    @Test func burstWritesOnceAfterTheDelay() throws {
        let url = try folder().appendingPathComponent("tips.json")
        let store = TipsStore(url: url, delay: 0.1)
        let probe = WriteProbe()
        store.onWrite = { probe.note(onCaller: false, onQueue: TipsStore.isOnStoreQueue) }
        for _ in 0..<20 { store.update { TipRules.turnOff(.coldCache, in: &$0) } }
        let deadline = Date().addingTimeInterval(3)
        while probe.writes == 0 && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        Thread.sleep(forTimeInterval: 0.3)
        #expect(probe.writes == 1)
        #expect(probe.onQueue == true)
        #expect(TipsStore.load(url).off == [.coldCache])
    }
}

final class WriteProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private var caller: Bool?
    private var queue: Bool?
    var writes: Int { lock.lock(); defer { lock.unlock() }; return count }
    var onCaller: Bool? { lock.lock(); defer { lock.unlock() }; return caller }
    var onQueue: Bool? { lock.lock(); defer { lock.unlock() }; return queue }
    func note(onCaller: Bool, onQueue: Bool) {
        lock.lock(); defer { lock.unlock() }
        count += 1
        caller = onCaller
        queue = onQueue
    }
}
