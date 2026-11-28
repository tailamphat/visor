import Foundation

/// What a fact in `ToolFacts` is about.
public enum ToolFactKind: String, CaseIterable, Sendable {
    /// Seconds a prompt cache entry lives by default.
    case cacheWindowDefault
    /// Seconds of the longer cache window a tool can ask for.
    case cacheWindowLong
    /// Instruction files loaded into every session, comma-separated (globs allowed).
    case instructionFiles
}

/// One documented fact about a tool, with the version it was checked for and where it says so.
public struct ToolFact: Equatable, Sendable {
    public let agent: TipAgent
    public let fact: ToolFactKind
    public let value: String
    public let checkedFor: String
    public let source: String
}

/// Facts tips use only where the data can't say (transcripts carry the cache window
/// per reply, so CacheClock measures it; these back the wording and Copilot's files).
public enum ToolFacts {
    public static let all: [ToolFact] = [
        ToolFact(agent: .claude, fact: .cacheWindowDefault, value: "300", checkedFor: "Claude Code 2.1.311",
                 source: "https://code.claude.com/docs/en/prompt-caching"),
        ToolFact(agent: .claude, fact: .cacheWindowLong, value: "3600", checkedFor: "Claude Code 2.1.311",
                 source: "https://code.claude.com/docs/en/prompt-caching"),
        ToolFact(agent: .claude, fact: .instructionFiles, value: "CLAUDE.md,.claude/CLAUDE.md,CLAUDE.local.md",
                 checkedFor: "Claude Code 2.1.311", source: "https://code.claude.com/docs/en/memory"),
        ToolFact(agent: .copilot, fact: .instructionFiles,
                 value: ".github/copilot-instructions.md,.github/instructions/*.instructions.md,AGENTS.md",
                 checkedFor: "Copilot CLI 1.0.107",
                 source: "https://docs.github.com/en/copilot/how-tos/configure-custom-instructions/add-repository-instructions"),
    ]

    public static func fact(_ agent: TipAgent, _ kind: ToolFactKind) -> ToolFact? {
        all.first { $0.agent == agent && $0.fact == kind }
    }

    public static func seconds(_ agent: TipAgent, _ kind: ToolFactKind) -> TimeInterval? {
        fact(agent, kind).flatMap { TimeInterval($0.value) }
    }

    public static func list(_ agent: TipAgent, _ kind: ToolFactKind) -> [String] {
        fact(agent, kind)?.value.split(separator: ",").map(String.init) ?? []
    }
}
