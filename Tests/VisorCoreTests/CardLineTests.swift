import Testing
@testable import VisorCore

/// Line 2 of an Agents card, highest priority first: the card never grows past its column,
/// a clash or Stuck text keeps its key words, the cost (outside these options), the mode
/// pill, then the model pill, which shows only at a readable width.
@Suite("CardLine")
struct CardLineTests {
    typealias Item = CardLine.Item

    // Widths at the card's real sizes (pt), from the QA screenshots.
    // Clash texts: "⇄ Claude Code too", "⇄ same file"; Stuck: "↻ failed 3x".
    static let clash = [100.0, 62]
    static let stuck = [62.0]

    static func width(_ item: Item, warnings: [Double] = clash) -> Double {
        switch item {
        case .lead(host: true): return 110
        case .lead(host: false): return 60
        case .warning(let n): return warnings[n]
        case .model(let text): return Double(text.count) * 6 + 12
        case .modelText(let text): return Double(text.count) * 5.5
        case .mode: return 58             // "auto-edit"
        case .leadTruncating, .warningTruncating: return 0
        }
    }

    static func pick(_ options: [[Item]], _ available: Double, warnings: [Double] = clash) -> [Item] {
        CardLine.pick(options, available: available, spacing: 4) { width($0, warnings: warnings) }
    }

    @Test func pillVariantsStayReadable() {
        #expect(ModelLabel.pillVariants("opus") == ["opus"])
        #expect(ModelLabel.pillVariants("sonnet") == ["sonnet"])
        #expect(ModelLabel.pillVariants("gpt-5") == ["gpt-5"])
        #expect(ModelLabel.pillVariants("gpt-5 codex") == ["gpt-5 code…", "gpt-5…"])
        #expect(ModelLabel.pillVariants("deepseek-r1-distill") == ["deepseek-r…", "deepse…"])
    }

    // The last option is what shows when nothing else fits: it never holds the model
    // pill, and its text truncates, so the line can't push the card past its column.
    @Test func fallbackNeverOverflows() {
        for warnings in 0...2 {
            for mode in [true, false] {
                for model in [nil, "opus", "deepseek-r1-distill"] {
                    let last = CardLine.options(warnings: warnings, mode: mode, model: model).last ?? []
                    #expect(!last.contains { if case .model = $0 { return true } else { return false } })
                    #expect(!last.contains { if case .modelText = $0 { return true } else { return false } })
                    if warnings > 0 {
                        // Beside a warning the cost outranks the mode pill: the last layout has neither pill.
                        #expect(last == [.warningTruncating(warnings - 1)])
                    } else {
                        #expect(last.allSatisfy { $0 == .mode || $0 == .leadTruncating(host: !mode) })
                    }
                }
            }
        }
    }

    // QA 35: three long labels on two-up cards, 136 pt of text, auto-edit on each.
    @Test func threeLongLabelsFitTheColumn() {
        let clash = Self.pick(CardLine.options(warnings: 2, mode: true, model: "deepseek-r1-distill"), 136)
        #expect(clash == [.warning(1), .mode])
        let stuck = Self.pick(CardLine.options(warnings: 1, mode: true, model: "gpt-5.1 codex"), 136, warnings: Self.stuck)
        #expect(stuck == [.warning(0), .mode])
        // A normal card with no cost: the shorter readable cut.
        let normal = Self.pick(CardLine.options(warnings: 0, mode: true, model: "acme-proxy-qwen3"), 136)
        #expect(normal == [.model("acme-p…"), .mode])
        // QA 32: beside a $0.01 cost (about 34 pt) no readable cut fits: the pill goes, never "ac…".
        // QA 32: beside a $0.01 cost (about 34 pt) no readable pill fits: the cut as text, never "ac…".
        let costly = Self.pick(CardLine.options(warnings: 0, mode: true, model: "acme-proxy-qwen3"), 136 - 34)
        #expect(costly == [.modelText("acme-p…"), .mode])
        for (line, warnings) in [(clash, Self.clash), (stuck, Self.stuck), (normal, Self.clash)] {
            let used = line.reduce(0) { $0 + Self.width($1, warnings: warnings) } + Double(max(0, line.count - 1)) * 4
            #expect(used <= 136)
        }
    }

    @Test func shortModelBesideTheMode() {
        #expect(Self.pick(CardLine.options(warnings: 0, mode: true, model: "opus"), 136 - 34)
                == [.model("opus"), .mode])
        #expect(Self.pick(CardLine.options(warnings: 0, mode: false, model: "opus"), 136)
                == [.lead(host: false), .model("opus")])
        // Stuck in bypass: "↻ failed 3x" and "no asks" whole, the pill only if it fits.
        #expect(Self.pick(CardLine.options(warnings: 1, mode: true, model: "sonnet"), 136, warnings: Self.stuck)
                == [.warning(0), .mode])
        #expect(Self.pick(CardLine.options(warnings: 1, mode: false, model: "sonnet"), 136, warnings: Self.stuck)
                == [.warning(0), .model("sonnet")])
    }

    // The mode pill outranks the model pill, which outranks the agent's name and host.
    @Test func dropOrder() {
        let options = CardLine.options(warnings: 0, mode: true, model: "opus")
        #expect(Self.pick(options, 400) == [.lead(host: true), .model("opus"), .mode])
        #expect(Self.pick(options, 170) == [.lead(host: false), .model("opus"), .mode])
        #expect(Self.pick(options, 100) == [.model("opus"), .mode])
        #expect(Self.pick(options, 90) == [.modelText("opus"), .mode])
        #expect(Self.pick(options, 60) == [.leadTruncating(host: false), .mode])
    }

    // Epic QA 18, 27d: sonnet + auto-edit + $1.01 leaves 40 pt, the pill needs 48. The model
    // takes the agent's slot as text; the agent's name shows only when no form of the model fits.
    @Test func modelBeforeTheAgentName() {
        let options = CardLine.options(warnings: 0, mode: true, model: "sonnet")
        #expect(Self.pick(options, 40 + 4 + 58) == [.modelText("sonnet"), .mode])
        #expect(Self.pick(options, 30 + 4 + 58) == [.leadTruncating(host: false), .mode])
        // QA 19: a long label, its readable cut as text.
        #expect(Self.pick(CardLine.options(warnings: 0, mode: true, model: "deepseek-r1-distill"), 40 + 4 + 58)
                == [.modelText("deepse…"), .mode])
        // Every layout holding the agent's name whole also holds the model pill.
        for option in options where option.contains(where: { if case .lead = $0 { return true } else { return false } }) {
            #expect(option.contains(.model("sonnet")))
        }
    }

    // Epic QA 27b: a clash or Stuck card shows its cost (beside these layouts); the mode pill
    // drops before it, the warning text stays whole.
    @Test func costBeforeModeOnWarnings() {
        let room = 136.0 - 25 - 4      // "$1.01" and its gap
        #expect(Self.pick(CardLine.options(warnings: 2, mode: true, model: "sonnet"), room) == [.warning(0)])
        #expect(Self.pick(CardLine.options(warnings: 2, mode: true, model: "sonnet"), 70) == [.warning(1)])
        #expect(Self.pick(CardLine.options(warnings: 1, mode: true, model: "sonnet"), room - 40, warnings: Self.stuck)
                == [.warning(0)])
        // With room, the mode pill still comes before the long text's agent name.
        #expect(Self.pick(CardLine.options(warnings: 2, mode: true, model: nil), 130) == [.warning(1), .mode])
    }

    @Test func noModelKeepsTodaysLine() {
        #expect(CardLine.options(warnings: 0, mode: true, model: nil)
                == [[.lead(host: true), .mode], [.leadTruncating(host: false), .mode]])
        #expect(CardLine.options(warnings: 0, mode: false, model: nil) == [[.leadTruncating(host: true)]])
    }
}
