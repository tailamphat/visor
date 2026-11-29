import Foundation
import Testing
@testable import VisorCore

/// The "Featured" block at the top of docs/features.md is the one source for the
/// pillars, trust line and highlights; `Featured` holds the same wording for the
/// app. These tests parse the block and require the two to match word for word.
@Suite("Featured")
struct FeaturedTests {
    private static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../..").standardized
    static let doc: String = {
        let url = repo.appendingPathComponent("docs/features.md")
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }()
    static var lines: [String] { doc.components(separatedBy: "\n") }

    /// The lines of the `## Featured` section, up to the next `## ` heading.
    static var block: [String] {
        guard let start = lines.firstIndex(of: "## Featured") else { return [] }
        let rest = lines[(start + 1)...]
        let end = rest.firstIndex { $0.hasPrefix("## ") } ?? rest.endIndex
        return Array(lines[start..<end])
    }

    /// The lines of one `### name` subsection of the block.
    static func sub(_ name: String) -> [String] {
        let block = block
        guard let start = block.firstIndex(of: "### \(name)") else { return [] }
        let rest = block[(start + 1)...]
        let end = rest.firstIndex { $0.hasPrefix("### ") } ?? rest.endIndex
        return Array(block[(start + 1)..<end])
    }

    /// Body rows of the first table in `lines`, as trimmed cells (header and rule skipped).
    static func rows(_ lines: [String]) -> [[String]] {
        let table = lines.filter { $0.hasPrefix("|") }
        return table.dropFirst(2).map { row in
            row.split(separator: "|", omittingEmptySubsequences: false)
                .dropFirst().dropLast()
                .map { $0.trimmingCharacters(in: .whitespaces) }
        }
    }

    /// The text after "- Label: " in a list line of `lines`.
    static func item(_ label: String, in lines: [String]) -> String? {
        let prefix = "- \(label): "
        return lines.first { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
    }

    /// GitHub's heading anchor: lower case, spaces to hyphens, punctuation dropped.
    static func slug(_ heading: String) -> String {
        heading.lowercased().compactMap { ch -> String? in
            if ch == " " { return "-" }
            if ch.isLetter || ch.isNumber || ch == "-" || ch == "_" { return String(ch) }
            return nil
        }.joined()
    }

    static var anchors: Set<String> {
        Set(lines.filter { $0.hasPrefix("#") }.map { line in
            slug(line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces))
        })
    }

    /// The text of a `### name` section anywhere in the doc.
    static func section(_ name: String) -> String {
        guard let start = lines.firstIndex(of: "### \(name)") else { return "" }
        let rest = lines[(start + 1)...]
        let end = rest.firstIndex { $0.hasPrefix("#") } ?? rest.endIndex
        return lines[start..<end].joined(separator: "\n")
    }

    @Test func featuredBlockComesFirst() {
        #expect(Self.lines.first { $0.hasPrefix("## ") } == "## Featured")
        let subs = Self.block.filter { $0.hasPrefix("### ") }
        #expect(subs == ["### Pillars", "### Trust", "### Welcome", "### Highlights", "### Keep it fresh"])
    }

    @Test func pillarsMatchTheDoc() {
        let parsed = Self.rows(Self.sub("Pillars")).map { cells -> Featured.Pillar? in
            guard cells.count == 3 else { return nil }
            return Featured.Pillar(title: cells[0], readme: cells[1], website: cells[2])
        }
        #expect(parsed == Featured.pillars.map { Optional($0) })
    }

    @Test func trustMatchesTheDoc() {
        let sub = Self.sub("Trust")
        #expect(Self.item("README", in: sub) == Featured.trust.readme)
        #expect(Self.item("Website", in: sub)?.components(separatedBy: " | ") == Featured.trust.chips)
        #expect(Self.item("Welcome", in: sub) == Featured.trust.welcome)
    }

    @Test func highlightsMatchTheDoc() {
        let parsed = Self.rows(Self.sub("Highlights")).map { cells -> Featured.Highlight? in
            guard cells.count == 5,
                  let open = cells[4].range(of: "](#"), cells[4].hasSuffix(")") else { return nil }
            let anchor = String(cells[4][open.upperBound...].dropLast())
            return Featured.Highlight(name: cells[0], readme: cells[1], websiteTitle: cells[2],
                                      website: cells[3], anchor: anchor)
        }
        #expect(parsed == Featured.highlights.map { Optional($0) })
    }

    @Test func slotsAreFixed() {
        #expect(Featured.pillars.count == 3)
        #expect(Featured.highlights.count == 6)
        #expect(Featured.highlights.last?.name == "The Office")
        let names = Featured.highlights.map(\.name)
        #expect(names.contains("Key spotted"))
        #expect(!names.contains("Clipboard and music"))
        #expect(Set(names).count == names.count)
        #expect(Set(Featured.pillars.map(\.title)).count == 3)
    }

    @Test func swapRuleIsStated() {
        let text = Self.sub("Keep it fresh").joined(separator: " ")
        #expect(text.contains("never more"))
        #expect(text.contains("swapping one out"))
    }

    @Test func missingEntriesExist() {
        for name in ["Key spotted", "Mode pill", "Cache clock", "Harness X-ray", "Model pill"] {
            #expect(Self.lines.contains("### \(name)"), "no entry for \(name)")
        }
        #expect(Self.section("MCP servers").contains("hidden"))
        let xray = Self.section("Harness X-ray")
        #expect(xray.contains("tips"))
        #expect(xray.contains("skill"))
    }

    static let link = try! NSRegularExpression(pattern: #"\]\(#([a-z0-9_-]+)\)"#)

    @Test func anchorsResolve() {
        let anchors = Self.anchors
        for highlight in Featured.highlights {
            #expect(anchors.contains(highlight.anchor), "no heading for #\(highlight.anchor)")
        }
        let doc = Self.doc as NSString
        for match in Self.link.matches(in: Self.doc, range: NSRange(location: 0, length: doc.length)) {
            let anchor = doc.substring(with: match.range(at: 1))
            #expect(anchors.contains(anchor), "no heading for #\(anchor)")
        }
    }

    @Test func copyHasNoEmDash() {
        let dash = "\u{2014}"
        var strings = Featured.pillars.flatMap { [$0.title, $0.readme, $0.website] }
        strings += Featured.highlights.flatMap { [$0.name, $0.readme, $0.websiteTitle, $0.website] }
        strings += [Featured.trust.readme, Featured.trust.welcome] + Featured.trust.chips
        #expect(!strings.contains { $0.contains(dash) })
        #expect(!Self.doc.contains(dash))
    }
    // MARK: The first-launch welcome

    @Test func welcomeCopyIsExact() {
        let w = Featured.welcome
        #expect(w.title == "Hi, I'm Visor")
        #expect(w.sub == "I'll open up here when your agents need you.")
        #expect(w.rows.map(\.mark) == ["!", "\u{2713}", "%"])
        #expect(w.rows.map(\.title) == ["Say yes from here", "Every agent at once", "Before you run out"])
        #expect(w.rows.map(\.line) == [
            "Allow or deny with Return or Esc, no terminal hunt.",
            "Hover me to see who works, who waits, what's done.",
            "Limits and pace; time left shows here when it's close.",
        ])
        #expect(w.button == "Get started")
    }

    @Test func welcomeRowsFollowThePillars() {
        let rows = Featured.welcome.rows
        #expect(rows.count == Featured.pillars.count)
        #expect(rows.map(\.pillar) == Array(Featured.pillars.indices))
    }

    @Test func welcomeMarksMatchTheirSymbols() {
        // The view draws `symbol`; `mark` is the same sign in the docs block.
        let symbols = ["!": "exclamationmark", "\u{2713}": "checkmark", "%": "percent"]
        for row in Featured.welcome.rows {
            #expect(symbols[row.mark] == row.symbol, "\(row.title): mark \(row.mark) but symbol \(row.symbol)")
        }
    }

    @Test func welcomeTrustIsTheTrustLine() {
        #expect(Featured.welcome.trust == Featured.trust.welcome)
        #expect(Self.item("Welcome", in: Self.sub("Trust")) == Featured.welcome.trust)
    }

    @Test func welcomeBlockMatchesFeatured() {
        let sub = Self.sub("Welcome")
        let w = Featured.welcome
        #expect(Self.item("Title", in: sub) == w.title)
        #expect(Self.item("Sub", in: sub) == w.sub)
        #expect(Self.item("Button", in: sub) == w.button)
        let rows = Self.rows(sub)
        #expect(rows == w.rows.map { [$0.mark, $0.title, $0.line] })
    }

    @Test func welcomeHeights() {
        #expect(Featured.Welcome.height == 260)
        #expect(Featured.Welcome.briefHeight == 112)
    }

    @Test func welcomeFitsTheWindow() {
        // NotchLayout: contentTop 8, inset NotchEars.panelInset, listMaxHeight 402, window 480.
        for notch in [32.0, 38.0] {
            let room = Featured.Welcome.room(notch: notch, contentTop: 8, inset: NotchEars.panelInset, maxPanel: 402)
            #expect(room >= Featured.Welcome.height)
            #expect(notch + 8 + Featured.Welcome.height + NotchEars.panelInset <= 402)
        }
        #expect(402 < 480)
    }

    @Test func welcomeDropsTrustFirst() {
        let full = Featured.Welcome.height
        #expect(Featured.Welcome.parts(room: full) == [.sub, .trust])
        #expect(Featured.Welcome.parts(room: full + 100) == [.sub, .trust])
        #expect(Featured.Welcome.parts(room: full - 1) == [.sub])
        #expect(Featured.Welcome.parts(room: full - Featured.Welcome.trustNeed) == [.sub])
        #expect(Featured.Welcome.parts(room: full - Featured.Welcome.trustNeed - 1) == [])
        #expect(Featured.Welcome.parts(room: 0) == [])
        // The room a panel gives is capped at the welcome's own height.
        #expect(Featured.Welcome.room(notch: 32, contentTop: 8, inset: 18, maxPanel: 402) == full)
        #expect(Featured.Welcome.room(notch: 32, contentTop: 8, inset: 18, maxPanel: 300) == 242)
    }

    @Test func welcomeCopyHasNoDashesOrKeys() {
        let w = Featured.welcome
        let strings = [w.title, w.sub, w.button, w.trust] + w.rows.flatMap { [$0.mark, $0.title, $0.line] }
        #expect(!strings.contains { $0.contains("\u{2014}") })
        #expect(!strings.contains { !KeyShapes.kinds(in: $0).isEmpty })
    }
}
