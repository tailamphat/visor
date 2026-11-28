import Darwin
import Foundation
import Testing
@testable import VisorCore

@Suite("Copilot instructions")
struct CopilotInstructionsTests {
    let home: String
    let project: String

    init() throws {
        // Under /private/tmp, not $TMPDIR: its per-user folder ("fpl6ns39431bzl5pf7gt9gsw0000gn") reads as an
        // opaque run, which `TipKey.isProject` refuses so no key-shaped folder is ever shown or saved.
        let base = "/private/tmp/visor-copilot-\(UUID().uuidString)"
        home = base
        project = base + "/shop"
        try FileManager.default.createDirectory(atPath: project + "/.github/instructions", withIntermediateDirectories: true)
    }

    private func file(_ relative: String, bytes: Int, in folder: String? = nil) throws {
        let path = (folder ?? project) + "/" + relative
        try Data(repeating: 0x61, count: bytes).write(to: URL(fileURLWithPath: path))
    }

    @Test func sumsToolFactsFiles() throws {
        try file(".github/copilot-instructions.md", bytes: 1_000)
        try file(".github/instructions/api.instructions.md", bytes: 2_000)
        try file(".github/instructions/web.instructions.md", bytes: 3_000)
        try file(".github/instructions/notes.md", bytes: 9_000)
        try file("AGENTS.md", bytes: 4_000)
        try file("README.md", bytes: 9_000)
        #expect(CopilotInstructions.measure(cwd: project, home: home)
            == CopilotInstructionSize(bytes: 5_000, files: 2, scopedBytes: 5_000, scopedFiles: 2))
    }

    @Test func emptyProjectMeasuresZero() {
        #expect(CopilotInstructions.measure(cwd: project, home: home) == CopilotInstructionSize(bytes: 0, files: 0))
    }

    @Test func skipsLinksAndFifos() throws {
        try file("big.md", bytes: 100_000, in: home)
        try FileManager.default.createSymbolicLink(atPath: project + "/AGENTS.md", withDestinationPath: home + "/big.md")
        #expect(mkfifo(project + "/.github/copilot-instructions.md", 0o600) == 0)
        try file(".github/instructions/a.instructions.md", bytes: 500)
        #expect(CopilotInstructions.measure(cwd: project, home: home) == CopilotInstructionSize(bytes: 0, files: 0, scopedBytes: 500, scopedFiles: 1))
    }

    @Test func refusesProtectedAndOutsideHome() throws {
        for folder in ["Desktop", "Documents", "Downloads"] {
            try FileManager.default.createDirectory(atPath: home + "/\(folder)/app", withIntermediateDirectories: true)
            #expect(CopilotInstructions.measure(cwd: home + "/\(folder)/app", home: home) == nil)
        }
        // Any case: the volume may be case-insensitive, so ~/desktop is ~/Desktop.
        #expect(CopilotInstructions.measure(cwd: home + "/desktop/app", home: home) == nil)
        #expect(CopilotInstructions.measure(cwd: home + "/DOCUMENTS/app", home: home) == nil)
        #expect(CopilotInstructions.measure(cwd: "/tmp", home: home) == nil)
        #expect(CopilotInstructions.measure(cwd: "shop", home: home) == nil)
        #expect(CopilotInstructions.measure(cwd: project + "\nx", home: home) == nil)
    }

    @Test func refusesDotDotAndLinkedDirs() throws {
        #expect(CopilotInstructions.measure(cwd: project + "/../shop", home: home) == nil)
        #expect(CopilotInstructions.measure(cwd: project + "/.", home: home) == nil)
        // A cwd that is a link out of home.
        let outside = FileManager.default.temporaryDirectory.appendingPathComponent("visor-out-\(UUID().uuidString)").path
        try FileManager.default.createDirectory(atPath: outside + "/.github", withIntermediateDirectories: true)
        try file(".github/copilot-instructions.md", bytes: 7_000, in: outside)
        try FileManager.default.createSymbolicLink(atPath: home + "/linked", withDestinationPath: outside)
        #expect(CopilotInstructions.measure(cwd: home + "/linked", home: home) == nil)
        // A linked .github or instructions folder is skipped.
        let other = home + "/other"
        try FileManager.default.createDirectory(atPath: other, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: other + "/.github", withDestinationPath: outside + "/.github")
        try file("AGENTS.md", bytes: 100, in: other)
        #expect(CopilotInstructions.measure(cwd: other, home: home) == CopilotInstructionSize(bytes: 100, files: 1))
        try FileManager.default.createDirectory(atPath: outside + "/.github/instructions", withIntermediateDirectories: true)
        try file(".github/instructions/x.instructions.md", bytes: 800, in: outside)
        try FileManager.default.removeItem(atPath: project + "/.github/instructions")
        try FileManager.default.createSymbolicLink(atPath: project + "/.github/instructions", withDestinationPath: outside + "/.github/instructions")
        try file(".github/copilot-instructions.md", bytes: 10)
        #expect(CopilotInstructions.measure(cwd: project, home: home) == CopilotInstructionSize(bytes: 10, files: 1))
    }

    @Test func neverOpensFiles() throws {
        try file("AGENTS.md", bytes: 2_500)
        #expect(chmod(project + "/AGENTS.md", 0o000) == 0)
        defer { chmod(project + "/AGENTS.md", 0o600) }
        #expect(CopilotInstructions.measure(cwd: project, home: home) == CopilotInstructionSize(bytes: 2_500, files: 1))
    }

    @Test func capsDirectoryEntries() throws {
        for index in 0..<(CopilotInstructions.maxEntries + 10) {
            try file(".github/instructions/r\(String(format: "%03d", index)).instructions.md", bytes: 1)
        }
        #expect(CopilotInstructions.measure(cwd: project, home: home)?.scopedFiles == CopilotInstructions.maxEntries)
    }

    @MainActor @Test func refusesMainThread() {
        // Stat calls can block on a network or iCloud folder: never on the main thread.
        #expect(CopilotInstructions.measure(cwd: project, home: home) == nil)
    }
}
