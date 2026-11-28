import Foundation
import Testing
@testable import VisorCore

/// One main-transcript reply at "2026-11-23T<time>Z" with the given cache use.
private func reply(_ id: String, at time: String, read: Int = 0, write5m: Int = 0, write1h: Int = 0,
                   model: String = "claude-opus-4-5", sidechain: Bool = false) -> String {
    let side = sidechain ? #""isSidechain":true,"# : ""
    return #"{"type":"assistant",\#(side)"requestId":"req_\#(id)","timestamp":"2026-11-23T\#(time)Z","message":{"id":"msg_\#(id)","model":"\#(model)","usage":{"input_tokens":10,"output_tokens":100,"cache_read_input_tokens":\#(read),"cache_creation":{"ephemeral_5m_input_tokens":\#(write5m),"ephemeral_1h_input_tokens":\#(write1h)}}}}"#
}

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private let day = "2026-11-23"

@Suite("Cold restarts")
struct ColdRestartTests {
    let dir: URL
    let path: String

    init() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("visor-cold-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        path = dir.appendingPathComponent("s1.jsonl").path
    }

    private func write(_ lines: [String], to file: String? = nil) throws {
        try Data(lines.map { $0 + "\n" }.joined().utf8).write(to: URL(fileURLWithPath: file ?? path))
    }

    private func tally(_ lines: [String]) throws -> ColdTally? {
        try write(lines)
        let reader = SessionCostReader(calendar: utc)
        _ = reader.read(transcript: path, session: "s1")
        return reader.coldRestarts(session: "s1")[day]
    }

    private let first = reply("1", at: "10:00:00", write5m: 60_000)

    @Test func coldReplyAfterGapCounts() throws {
        let cold = try tally([first, reply("2", at: "10:07:00", write5m: 62_000)])
        #expect(cold == ColdTally(restarts: 1, tokens: 62_000, longWindow: false))
    }

    @Test func aboutZeroReadStillCold() throws {
        let cold = try tally([first, reply("2", at: "10:07:00", read: 3_000, write5m: 62_000)])
        #expect(cold?.restarts == 1)
    }

    @Test func notCountedFirstReply() throws {
        #expect(try tally([first]) == nil)
    }

    @Test func notCountedInsideWindow() throws {
        // A compact or a model switch: cold-looking, but inside the window.
        #expect(try tally([first, reply("2", at: "10:04:00", write5m: 62_000)]) == nil)
    }

    @Test func notCountedWarm() throws {
        #expect(try tally([first, reply("2", at: "10:07:00", read: 50_000, write5m: 62_000)]) == nil)
    }

    @Test func notCountedSmallWrite() throws {
        #expect(try tally([first, reply("2", at: "10:07:00", write5m: 49_999)]) == nil)
    }

    @Test func notCountedOneHourCacheAt30Min() throws {
        let long = reply("1", at: "10:00:00", write1h: 60_000)
        #expect(try tally([long, reply("2", at: "10:30:00", write1h: 62_000)]) == nil)
    }

    @Test func oneHourCacheAfter61MinCounts() throws {
        let long = reply("1", at: "10:00:00", write1h: 60_000)
        #expect(try tally([long, reply("2", at: "11:01:00", write1h: 62_000)]) == ColdTally(restarts: 1, tokens: 62_000, longWindow: true))
    }

    @Test func notCountedSidechain() throws {
        #expect(try tally([first, reply("2", at: "10:07:00", write5m: 62_000, sidechain: true)]) == nil)
    }

    @Test func notCountedSynthetic() throws {
        #expect(try tally([first, reply("2", at: "10:07:00", write5m: 62_000, model: "<synthetic>")]) == nil)
    }

    @Test func notCountedHelperTranscript() throws {
        try write([first])
        let helpers = (path as NSString).deletingPathExtension + "/subagents"
        try FileManager.default.createDirectory(atPath: helpers, withIntermediateDirectories: true)
        try write([reply("h1", at: "10:00:00", write5m: 60_000), reply("h2", at: "10:07:00", write5m: 62_000)],
                  to: helpers + "/agent-a1.jsonl")
        let reader = SessionCostReader(calendar: utc)
        _ = reader.read(transcript: path, session: "s1")
        #expect(reader.coldRestarts(session: "s1").isEmpty)
    }

    @Test func notCountedRepeatedBlock() throws {
        let cold = reply("2", at: "10:07:00", write5m: 62_000)
        #expect(try tally([first, cold, cold])?.restarts == 1)
    }

    @Test func readsOnlyAppendedBytes() throws {
        try write([first])
        let reader = SessionCostReader(calendar: utc)
        _ = reader.read(transcript: path, session: "s1")
        let line = reply("2", at: "10:07:00", write5m: 62_000) + "\n"
        let handle = try #require(FileHandle(forWritingAtPath: path))
        try handle.seekToEnd()
        handle.write(Data(line.utf8))
        try handle.close()
        _ = reader.read(transcript: path, session: "s1")
        #expect(reader.lastBytesRead == line.utf8.count)
        #expect(reader.coldRestarts(session: "s1")[day]?.restarts == 1)
    }

    @Test func daysFollowTheCalendar() throws {
        try write([reply("1", at: "23:50:00", write5m: 60_000), reply("2", at: "23:58:00", write5m: 62_000)])
        var tokyo = Calendar(identifier: .gregorian)
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let reader = SessionCostReader(calendar: tokyo)
        _ = reader.read(transcript: path, session: "s1")
        #expect(reader.coldRestarts(session: "s1")["2026-11-24"]?.restarts == 1)
    }

    // MARK: Ledger

    private let now = ISODate.parse("2026-11-23T18:00:00Z")!

    private func cold(_ id: Int, _ time: String = "10:07:00", tokens: Int = 60_000, long: Bool = false) -> ColdReply {
        ColdReply(id: id, tokens: tokens, at: ISODate.parse("2026-11-23T\(time)Z")!, longWindow: long)
    }

    private func today(_ ledger: ColdRestartLedger, _ project: String = "/Users/me/shop", at date: Date? = nil) -> ColdTally? {
        ledger.today(project: project, now: date ?? now, calendar: utc)
    }

    @Test func ledgerSumsProjectSessionsPerDay() {
        var ledger = ColdRestartLedger()
        ledger.record(session: "a", project: "/Users/me/shop", replies: [day: [cold(1), cold(2)]], now: now, calendar: utc)
        ledger.record(session: "b", project: "/Users/me/shop", replies: [day: [cold(3)]], now: now, calendar: utc)
        ledger.record(session: "c", project: "/Users/me/blog", replies: [day: [cold(4), cold(5)]], now: now, calendar: utc)
        #expect(today(ledger) == ColdTally(restarts: 3, tokens: 180_000, longWindow: false))
        // A later read of the same session replaces its replies, never adds them twice.
        ledger.record(session: "a", project: "/Users/me/shop", replies: [day: [cold(1), cold(2), cold(6)]], now: now, calendar: utc)
        #expect(today(ledger)?.restarts == 4)
    }

    @Test func ledgerReplacesSessionOnReRecord() {
        var ledger = ColdRestartLedger()
        ledger.record(session: "a", project: "/Users/me/shop", replies: [day: [cold(1), cold(2)]], now: now, calendar: utc)
        // Rewritten transcript, read again with nothing cold.
        ledger.record(session: "a", project: "/Users/me/shop", replies: [:], now: now, calendar: utc)
        #expect(today(ledger) == nil)
        ledger.record(session: "a", project: "/Users/me/shop", replies: [day: [cold(1), cold(2)]], now: now, calendar: utc)
        // The session's cwd changed: it counts under the new project only.
        ledger.record(session: "a", project: "/Users/me/blog", replies: [day: [cold(1), cold(2)]], now: now, calendar: utc)
        #expect(today(ledger) == nil)
        #expect(today(ledger, "/Users/me/blog")?.restarts == 2)
    }

    @Test func ledgerCountsForkedRepliesOnce() throws {
        // A forked resume copies today's replies into a new transcript.
        let lines = [first, reply("2", at: "10:07:00", write5m: 62_000), reply("3", at: "10:20:00", write5m: 63_000)]
        try write(lines)
        let fork = dir.appendingPathComponent("s2.jsonl").path
        try write(lines + [reply("4", at: "10:40:00", write5m: 64_000)], to: fork)
        let reader = SessionCostReader(calendar: utc)
        _ = reader.read(transcript: path, session: "s1")
        _ = reader.read(transcript: fork, session: "s2")
        var ledger = ColdRestartLedger()
        ledger.record(session: "s1", project: "/Users/me/shop", replies: reader.coldReplies(session: "s1"), now: now, calendar: utc)
        ledger.record(session: "s2", project: "/Users/me/shop", replies: reader.coldReplies(session: "s2"), now: now, calendar: utc)
        #expect(today(ledger) == ColdTally(restarts: 3, tokens: 189_000, longWindow: false))
    }

    @Test func ledgerKeepsEndedSessionToday() throws {
        try write([first, reply("2", at: "10:07:00", write5m: 62_000)])
        let reader = SessionCostReader(calendar: utc)
        _ = reader.read(transcript: path, session: "s1")
        var ledger = ColdRestartLedger()
        ledger.record(session: "s1", project: "/Users/me/shop", replies: reader.coldReplies(session: "s1"), now: now, calendar: utc)
        reader.forget(keeping: [])
        #expect(today(ledger)?.restarts == 1)
    }

    @Test func ledgerKeepsOnlyToday() {
        var ledger = ColdRestartLedger()
        let yesterday = ColdReply(id: 9, tokens: 1, at: now.addingTimeInterval(-86_400), longWindow: false)
        ledger.record(session: "a", project: "/Users/me/shop", replies: ["2026-11-22": [yesterday], day: [cold(1)]], now: now, calendar: utc)
        #expect(today(ledger)?.restarts == 1)
        let tomorrow = now.addingTimeInterval(86_400)
        #expect(today(ledger, at: tomorrow) == nil)
        // Recording on a new day drops the old one.
        ledger.record(session: "b", project: "/Users/me/blog", replies: [:], now: tomorrow, calendar: utc)
        #expect(ledger.isEmpty)
    }

    @Test func longWindowFollowsLatestRestart() {
        var ledger = ColdRestartLedger()
        ledger.record(session: "a", project: "/Users/me/shop", replies: [day: [cold(1, "10:00:00", long: true)]], now: now, calendar: utc)
        ledger.record(session: "b", project: "/Users/me/shop", replies: [day: [cold(2, "11:00:00")]], now: now, calendar: utc)
        #expect(today(ledger)?.longWindow == false)
        ledger.record(session: "b", project: "/Users/me/shop", replies: [day: [cold(2, "09:00:00")]], now: now, calendar: utc)
        #expect(today(ledger)?.longWindow == true)
    }
}
