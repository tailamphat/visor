import Foundation

/// Screens MCP server and tool names where they enter Visor (hook tool names, config keys,
/// X-ray listings): a name shaped like a key is replaced before it is stored, so the line,
/// list, rows, hovers, counts and tips only ever see a neutral label. The raw name is never kept.
public enum MCPName {
    /// Starts every hidden id: a control character, which `MCPConfig.isValidName` refuses,
    /// so no real server name can equal one.
    static let hiddenMark: Character = "\u{1}"
    /// Shown for a key-shaped tool name.
    public static let hiddenTool = "hidden tool"
    /// Shown for a key-shaped name with no kind `KeyShapes` knows.
    public static let hiddenName = "hidden name"

    /// Shaped like a key: mixed case with digits from 20 characters (the whole name when it
    /// has no spaces, else each space-separated part), or `hasKeyShape`. A sentence-like
    /// config name ("claude.ai Figma") or a non-ASCII one is not a key.
    public static func isKeyShaped(_ name: String) -> Bool {
        let utf8 = name.utf8
        if utf8.contains(0x20) {
            if utf8.split(separator: 0x20).contains(where: { isMixedRun($0) }) { return true }
        } else if isMixedRun(utf8) {
            return true
        }
        return hasKeyShape(name)
    }

    /// An opaque run, a long upper-case run, or any shape `KeyShapes` knows, also with every
    /// separator read as a space. Looser than `isKeyShaped` (no mixed-case rule), for folder
    /// names (`TipKey.isProject`).
    static func hasKeyShape(_ name: String) -> Bool {
        TipKey.hasOpaqueRun(name.utf8) || TipKey.hasUpperRun(name.utf8) || kind(name) != nil
    }

    /// 20+ bytes holding upper case, lower case and digits.
    private static func isMixedRun<S: Collection>(_ bytes: S) -> Bool where S.Element == UInt8 {
        guard bytes.count >= 20 else { return false }
        var upper = false, lower = false, digit = false
        for c in bytes {
            switch c {
            case 0x30...0x39: digit = true
            case 0x41...0x5A: upper = true
            case 0x61...0x7A: lower = true
            default: break
            }
        }
        return upper && lower && digit
    }

    /// Decided on the name and on its tool-name form (`MCPTool.sanitised`: spaces become
    /// "_"), so a config name and its hook calls always get the same answer.
    static func isKeyShapedEitherForm(_ name: String) -> Bool {
        isKeyShaped(name) || isKeyShaped(MCPTool.sanitised(name))
    }

    /// The name unchanged, or a hidden id: the mark, the kind and a short per-launch tag of
    /// the sanitised name, so the same server from a config file and from hook calls joins
    /// into one row and two hidden servers stay two. The tag says nothing about the name.
    public static func screen(_ name: String) -> String {
        guard !name.hasPrefix(String(hiddenMark)), isKeyShapedEitherForm(name) else { return name }
        let form = MCPTool.sanitised(name)
        var hasher = Hasher()
        hasher.combine(form)
        let tag = String(UInt32(truncatingIfNeeded: hasher.finalize()), radix: 16)
        // The kind from the tool-name form first, so both forms give one id.
        return "\(hiddenMark)\((kind(form) ?? kind(name))?.rawValue ?? "name"):\(tag)"
    }

    /// A tool name unchanged, or "hidden tool".
    public static func screenTool(_ name: String) -> String {
        isKeyShaped(name) ? hiddenTool : name
    }

    /// A hook tool name as shown on cards: `mcp__<server>__<tool>` with a key-shaped server or
    /// tool as its label ("mcp__hidden GitHub token__list"); any other key-shaped tool name
    /// as "hidden tool". Display only: the tool name decisions and replies read is unchanged.
    public static func shownTool(_ tool: String) -> String {
        if tool.hasPrefix("mcp__"), let call = MCPTool.parse(tool, provider: "claude") {
            let server = label(screen(call.server)), name = screenTool(call.tool)
            return server == call.server && name == call.tool ? tool : "mcp__\(server)__\(name)"
        }
        return isKeyShapedEitherForm(tool) ? hiddenTool : tool
    }

    public static func isHidden(_ id: String) -> Bool { id.hasPrefix(String(hiddenMark)) }

    /// What to show for a name or hidden id: "hidden GitHub token", "hidden name", or the name.
    public static func label(_ id: String) -> String {
        guard isHidden(id) else { return id }
        let kind = id.dropFirst().split(separator: ":").first.flatMap { KeyKind(rawValue: String($0)) }
        return kind.map { "hidden \($0.label)" } ?? hiddenName
    }

    /// A shown label for a hidden name, also as a tool id spells it ("hidden_GitHub_token"),
    /// so a hidden server never becomes a tip's subject.
    public static func isLabel(_ name: String) -> Bool { labelKeys.contains(XRayScanner.key(name)) }

    static let labelKeys: Set<String> = Set(([hiddenName] + KeyKind.allCases.map { "hidden \($0.label)" }).map(XRayScanner.key))

    /// The kind `KeyShapes` finds in the name, or in it with every non-alphanumeric as a space
    /// (KeyShapes wants a boundary before a key, which "_" or a letter isn't).
    static func kind(_ name: String) -> KeyKind? {
        if let found = KeyShapes.kinds(in: name).first { return found }
        let spaced = String(decoding: name.utf8.map { isAlphanumeric($0) ? $0 : 0x20 }, as: UTF8.self)
        return KeyShapes.kinds(in: spaced).first
    }

    private static func isAlphanumeric(_ c: UInt8) -> Bool {
        (0x30...0x39).contains(c) || (0x41...0x5A).contains(c) || (0x61...0x7A).contains(c) || c >= 0x80
    }
}
