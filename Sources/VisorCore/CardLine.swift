import Foundation

/// Line 2 of an Agents card as ordered layouts, tried first to last (`ViewThatFits` in the
/// app, `pick` here). Priority, highest first: the card never grows past its column (the
/// last layout only truncates); a clash or Stuck text keeps its key words; the cost (drawn
/// beside these layouts, so it outranks the mode pill); the mode pill; the model, as a pill
/// or else as plain text in the agent's slot, only at a readable width
/// (`ModelLabel.pillVariants`); then the agent's name and host, which drop first.
public enum CardLine {
    public enum Item: Equatable, Sendable {
        /// "Claude Code · Ghostty" (host) or "Claude Code", whole.
        case lead(host: Bool)
        /// The same, truncating: only in the last layout.
        case leadTruncating(host: Bool)
        /// The nth warning text, whole: 0 is the full one ("⇄ Claude Code too"), later ones shorter ("⇄ same file").
        case warning(Int)
        /// The nth warning text, truncating: only in the last layout.
        case warningTruncating(Int)
        /// The model pill with this text, whole.
        case model(String)
        /// The model as plain text in the agent's slot, whole: when no pill fits.
        case modelText(String)
        /// The mode pill, whole.
        case mode
    }

    /// The layouts to try, in order. `warnings` is how many forms the clash or Stuck text
    /// has (0 for a normal line), longest first.
    public static func options(warnings: Int, mode: Bool, model: String?) -> [[Item]] {
        let tail: [Item] = mode ? [.mode] : []
        let variants = model.map(ModelLabel.pillVariants) ?? []
        var options: [[Item]] = []
        if warnings > 0 {
            for text in 0..<warnings {
                for v in variants { options.append([.warning(text), .model(v)] + tail) }
                options.append([.warning(text)] + tail)
            }
            // The cost beside the line outranks the mode pill: then the warning alone.
            if mode { for text in 0..<warnings { options.append([.warning(text)]) } }
            options.append([.warningTruncating(warnings - 1)])
        } else if variants.isEmpty {
            if mode { options.append([.lead(host: true), .mode]) }
            options.append([.leadTruncating(host: !mode)] + tail)
        } else {
            let first = variants[0]
            options.append([.lead(host: true), .model(first)] + tail)
            options.append([.lead(host: false), .model(first)] + tail)
            for v in variants { options.append([.model(v)] + tail) }
            // No pill fits: the model as text takes the agent's slot before the agent's name.
            for v in variants { options.append([.modelText(v)] + tail) }
            options.append([.leadTruncating(host: !mode)] + tail)
        }
        return options
    }

    /// The first layout whose whole items fit `available`, else the last one; what
    /// `ViewThatFits` does with the same layouts. Truncating items count as zero.
    public static func pick(_ options: [[Item]], available: Double, spacing: Double,
                            width: (Item) -> Double) -> [Item] {
        for option in options {
            let used = option.reduce(0) { $0 + width($1) } + Double(max(0, option.count - 1)) * spacing
            if used <= available { return option }
        }
        return options.last ?? []
    }
}
