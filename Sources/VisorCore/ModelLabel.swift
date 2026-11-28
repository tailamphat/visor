import Foundation

/// A model id as a short label for a card: "opus" from "claude-opus-4-5-20251101" or
/// "claude-3.7-sonnet", "gpt-5 codex" from "gpt-5-codex", "o4 mini" from "o4-mini".
/// Claude keeps only the family, so a version bump is the same label; OpenAI keeps the
/// version. Placeholders ("<synthetic>", empty) give nil; other names come lowercased
/// and cut to `HelperStats.maxName`. Pure, no regex: cheap enough for every reply.
public enum ModelLabel {
    public static func short(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty, lower != "<synthetic>" else { return nil }
        // Cloud ids: "us.anthropic.claude-sonnet-4-5-...-v1:0", "claude-opus-4-1@20250805".
        if let claude = lower.range(of: "claude-") {
            let id = lower[claude.upperBound...].prefix { $0 != ":" && $0 != "@" }
            // Dots fold to dashes as in `TokenLedger.modelName`; the first word part is the family.
            let parts = id.replacingOccurrences(of: ".", with: "-").split(separator: "-")
            return parts.first { Int($0) == nil }.map(String.init) ?? cut(lower)
        }
        if lower.hasPrefix("gpt-") {
            let parts = lower.dropFirst("gpt-".count).split(separator: "-")
            guard let version = parts.first else { return cut(lower) }
            return openAI("gpt-" + version, rest: parts.dropFirst())
        }
        if isOSeries(lower) {
            let parts = lower.split(separator: "-")
            return openAI(String(parts[0]), rest: parts.dropFirst())
        }
        return cut(lower)
    }

    /// The model peek's right side: "opus → sonnet", or "model changed" when the earlier label
    /// is unknown. A pair longer than `peekTextMax` shows only the new model ("now gpt-5 codex"),
    /// cut to `peekLabelMax`, so the side stays inside `NotchEars.maxWidth`; the hover has both whole.
    public static func peekText(from: String?, to: String) -> String {
        guard let from else { return "model changed" }
        let pair = from + " → " + to
        return pair.count <= peekTextMax ? pair : "now " + peekLabel(to)
    }

    /// About what 140 pt (`NotchEars.maxWidth` less its insets) holds at the peek's type size.
    static let peekTextMax = 19
    /// The most of one label the peek shows after "now ".
    static let peekLabelMax = 13

    private static func peekLabel(_ label: String) -> String {
        label.count > peekLabelMax ? String(label.prefix(peekLabelMax)) + "…" : label
    }

    /// The model peek's hover line: "Claude Code in api switched model: opus → sonnet".
    public static func hover(agent: String, project: String?, from: String?, to: String) -> String {
        let place = project.map { $0.isEmpty ? "" : " in " + $0 } ?? ""
        return agent + place + " switched model: " + (from.map { $0 + " → " + to } ?? "now " + to)
    }

    /// The most of a label the card pill shows before "…".
    static let pillMax = 10

    /// A card pill's text: the label, cut to `pillMax` with "…" so the pill is shortened
    /// rather than dropped on a tight line; the hover has it whole.
    public static func pill(_ label: String) -> String {
        guard label.count > pillMax else { return label }
        let cut = String(label.prefix(pillMax))
        return cut.trimmingCharacters(in: .whitespaces) + "…"
    }

    /// The fewest characters a cut pill keeps before "…": shorter is unreadable.
    static let pillMin = 6

    /// The pill's readable forms, widest first: the label whole when short (opus, sonnet,
    /// gpt-5), else cut to `pillMax`, then to `pillMin`, each with "…". Never narrower.
    public static func pillVariants(_ label: String) -> [String] {
        guard label.count > pillMin + 1 else { return [label] }
        var out = [pill(label)]
        let short = String(label.prefix(pillMin)).trimmingCharacters(in: .whitespaces) + "…"
        if short != out[0] { out.append(short) }
        return out
    }

    /// A card's hover line for its model: "Model: sonnet, was opus"; nil without a label.
    public static func cardHelp(current: String?, previous: String?) -> String? {
        guard let current else { return nil }
        return "Model: " + current + (previous.map { ", was " + $0 } ?? "")
    }

    /// The base name plus its first variant word ("codex", "mini"), skipping date parts.
    private static func openAI(_ base: String, rest: ArraySlice<Substring>) -> String {
        guard let variant = rest.first(where: { Int($0) == nil }) else { return base }
        return base + " " + variant
    }

    /// "o1", "o3", "o4-mini": an "o", a digit, then nothing or a dash.
    private static func isOSeries(_ name: String) -> Bool {
        let head = name.split(separator: "-", maxSplits: 1).first ?? ""
        return head.count >= 2 && head.first == "o" && Int(head.dropFirst()) != nil
    }

    private static func cut(_ name: String) -> String { String(name.prefix(HelperStats.maxName)) }
}
