import Foundation
import Testing
@testable import VisorCore

@Suite("Tool facts")
struct ToolFactsTests {
    @Test func everyFactHasValueVersionAndHttpsSource() {
        #expect(!ToolFacts.all.isEmpty)
        for fact in ToolFacts.all {
            #expect(!fact.value.isEmpty)
            #expect(!fact.checkedFor.isEmpty)
            #expect(fact.source.hasPrefix("https://"))
        }
        let keys = ToolFacts.all.map { "\($0.agent.rawValue)|\($0.fact.rawValue)" }
        #expect(Set(keys).count == keys.count)
    }

    @Test func claudeCacheWindows() {
        #expect(ToolFacts.seconds(.claude, .cacheWindowDefault) == 300)
        #expect(ToolFacts.seconds(.claude, .cacheWindowLong) == 3600)
        #expect(ToolFacts.fact(.claude, .cacheWindowDefault)?.source == "https://code.claude.com/docs/en/prompt-caching")
    }

    @Test func copilotInstructionFiles() {
        let files = ToolFacts.list(.copilot, .instructionFiles)
        #expect(files.contains(".github/copilot-instructions.md"))
        #expect(files.contains(".github/instructions/*.instructions.md"))
        #expect(ToolFacts.fact(.copilot, .instructionFiles)?.source.hasPrefix("https://docs.github.com/") == true)
        #expect(ToolFacts.list(.claude, .instructionFiles).contains("CLAUDE.md"))
    }
}
