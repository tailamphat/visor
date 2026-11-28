import Testing
@testable import VisorCore

@Suite("ModelPeekText")
struct ModelPeekTextTests {
    @Test func fromAndTo() {
        #expect(ModelLabel.peekText(from: "opus", to: "sonnet") == "opus → sonnet")
        #expect(ModelLabel.peekText(from: "gpt-5", to: "gpt-5 codex") == "gpt-5 → gpt-5 codex")
    }

    // The closed notch's side holds at most `NotchEars.maxWidth` (140 pt, about 19 characters
    // of text): a longer pair shows only where it went, cut; the hover keeps both whole.
    @Test func longPairsShowOnlyTheNewModel() {
        let long = String(repeating: "x", count: 40)
        #expect(ModelLabel.peekText(from: "gpt-5", to: "gpt-5 codex") == "gpt-5 → gpt-5 codex")
        #expect(ModelLabel.peekText(from: "gpt-5.1 codex", to: "gpt-5 codex") == "now gpt-5 codex")
        #expect(ModelLabel.peekText(from: long, to: "sonnet") == "now sonnet")
        #expect(ModelLabel.peekText(from: "opus", to: long) == "now " + String(repeating: "x", count: 13) + "…")
        #expect(ModelLabel.peekText(from: nil, to: long) == "model changed")
        for from in ["opus", "gpt-5.1 codex", long] {
            for to in ["haiku", "gpt-5 codex", long] {
                #expect(ModelLabel.peekText(from: from, to: to).count <= ModelLabel.peekTextMax)
            }
        }
        #expect(ModelLabel.hover(agent: "Claude Code", project: nil, from: "opus", to: long)
                == "Claude Code switched model: opus → " + long)
    }

    // QA case 11: a long OpenAI id after sonnet shows only the new model, inside the side.
    @Test func longOpenAIIdAfterSonnet() {
        let to = ModelLabel.short("gpt-5.1-codex-max-preview-extra")
        #expect(to == "gpt-5.1 codex")
        #expect(ModelLabel.peekText(from: "sonnet", to: to ?? "") == "now gpt-5.1 codex")
    }

    // The card pill is cut rather than dropped: about 10 characters, then "…".
    @Test func pillLabelIsCut() {
        #expect(ModelLabel.pill("opus") == "opus")
        #expect(ModelLabel.pill("gpt-5 mini") == "gpt-5 mini")
        #expect(ModelLabel.pill("gpt-5 codex") == "gpt-5 code…")
        #expect(ModelLabel.pill("gpt-5.1 codex") == "gpt-5.1 co…")
        #expect(ModelLabel.pill("abcdefghi jklmn") == "abcdefghi…")
        #expect(ModelLabel.pill(String(repeating: "x", count: 40)) == String(repeating: "x", count: 10) + "…")
    }

    @Test func unknownFrom() {
        #expect(ModelLabel.peekText(from: nil, to: "sonnet") == "model changed")
    }

    @Test func cardHelp() {
        #expect(ModelLabel.cardHelp(current: "sonnet", previous: "opus") == "Model: sonnet, was opus")
        #expect(ModelLabel.cardHelp(current: "opus", previous: nil) == "Model: opus")
        #expect(ModelLabel.cardHelp(current: nil, previous: nil) == nil)
        #expect(ModelLabel.cardHelp(current: nil, previous: "opus") == nil)
    }

    @Test func hover() {
        #expect(ModelLabel.hover(agent: "Claude Code", project: "api", from: "opus", to: "sonnet")
                == "Claude Code in api switched model: opus → sonnet")
        #expect(ModelLabel.hover(agent: "Claude Code", project: nil, from: "opus", to: "sonnet")
                == "Claude Code switched model: opus → sonnet")
        #expect(ModelLabel.hover(agent: "Claude Code", project: "", from: nil, to: "sonnet")
                == "Claude Code switched model: now sonnet")
    }
}

// The model peek is the least urgent news: it waits behind every peek but routine
// news that comes again on its own, and is never used up while it could not be seen.
@Suite("ModelPeekGate")
struct ModelPeekGateTests {
    @Test func heldWhileLockedOrOpen() {
        #expect(!ModelPeekGate.shows(over: .nothing, locked: true, expanded: false))
        #expect(!ModelPeekGate.shows(over: .nothing, locked: false, expanded: true))
        #expect(!ModelPeekGate.shows(over: .passing, locked: true, expanded: true))
    }

    @Test func waitsBehindHeldPeeks() {
        #expect(!ModelPeekGate.shows(over: .held, locked: false, expanded: false))
    }

    // A model peek replaced before it could be read comes back; one already seen does not.
    @Test func rearmsOnlyWhenBarelySeen() {
        #expect(ModelPeekGate.rearms(shownFor: 0))
        #expect(ModelPeekGate.rearms(shownFor: 1.4))
        #expect(!ModelPeekGate.rearms(shownFor: 1.5))
        #expect(!ModelPeekGate.rearms(shownFor: 4))
    }

    @Test func passesRoutineNews() {
        #expect(ModelPeekGate.shows(over: .nothing, locked: false, expanded: false))
        #expect(ModelPeekGate.shows(over: .passing, locked: false, expanded: false))
    }
}
