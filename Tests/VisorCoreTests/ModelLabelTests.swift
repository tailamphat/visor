import Testing
@testable import VisorCore

@Suite("Model label")
struct ModelLabelTests {
    @Test func claudeFamilies() {
        #expect(ModelLabel.short("claude-opus-4-5-20251101") == "opus")
        #expect(ModelLabel.short("claude-opus-4.5") == "opus")
        #expect(ModelLabel.short("CLAUDE-Opus-4-1") == "opus")
        #expect(ModelLabel.short("claude-sonnet-4-5-20250929") == "sonnet")
        #expect(ModelLabel.short("claude-3-7-sonnet-20250219") == "sonnet")
        #expect(ModelLabel.short("claude-3.5-haiku") == "haiku")
        #expect(ModelLabel.short("claude-haiku-4-5") == "haiku")
    }

    @Test func openAINames() {
        #expect(ModelLabel.short("gpt-5") == "gpt-5")
        #expect(ModelLabel.short("GPT-5-codex") == "gpt-5 codex")
        #expect(ModelLabel.short("gpt-5.1-codex-max") == "gpt-5.1 codex")
        #expect(ModelLabel.short("gpt-5-mini") == "gpt-5 mini")
        #expect(ModelLabel.short("gpt-4o-2024-08-06") == "gpt-4o")
        #expect(ModelLabel.short("o3") == "o3")
        #expect(ModelLabel.short("o4-mini") == "o4 mini")
        #expect(ModelLabel.short("o3-2025-04-16") == "o3")
    }

    /// Cloud ids carry a provider prefix and a version end ("-v1:0", "@date").
    @Test func prefixedCloudIds() {
        let region = "us", vendor = "anthropic"
        #expect(ModelLabel.short(region + "." + vendor + ".claude-sonnet-4-5-20250929-v1:0") == "sonnet")
        #expect(ModelLabel.short(vendor + ".claude-3-5-haiku-20241022-v1:0") == "haiku")
        #expect(ModelLabel.short("claude-opus-4-1@20250805") == "opus")
    }

    @Test func placeholdersGiveNil() {
        #expect(ModelLabel.short("<synthetic>") == nil)
        #expect(ModelLabel.short("") == nil)
        #expect(ModelLabel.short("   ") == nil)
        #expect(ModelLabel.short(nil) == nil)
    }

    @Test func unknownNamesAreCut() {
        let long = "Acme-Model-" + String(repeating: "x", count: 49)
        #expect(ModelLabel.short(long) == String(long.lowercased().prefix(HelperStats.maxName)))
        #expect(ModelLabel.short("Mistral-Large") == "mistral-large")
    }
}
