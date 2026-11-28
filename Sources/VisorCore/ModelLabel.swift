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
