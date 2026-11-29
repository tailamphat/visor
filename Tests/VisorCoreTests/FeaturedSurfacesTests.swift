import Foundation
import Testing
@testable import VisorCore

/// The README top and the website hero copy the pillars, trust line and highlights
/// from `Featured` (the "Featured" block of docs/features.md) word for word. These
/// tests read both files and look for every string, so an edit in one place fails here.
@Suite("Featured surfaces")
struct FeaturedSurfacesTests {
    private static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../..").standardized

    static func read(_ path: String) -> String {
        (try? String(contentsOf: repo.appendingPathComponent(path), encoding: .utf8)) ?? ""
    }

    static let readmeRaw = read("README.md")
    /// The README with bold marks removed, so "**Name**: line" reads "Name: line".
    static let readme = readmeRaw.replacingOccurrences(of: "**", with: "")
    static let site = read("docs/index.html")

    /// Visible text of an HTML fragment: tags dropped, the few entities the page uses
    /// decoded, curly apostrophes made straight and whitespace collapsed.
    static func text(_ html: String) -> String {
        var s = html.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        for (entity, char) in [("&#39;", "'"), ("&rsquo;", "'"), ("\u{2019}", "'"), ("&nbsp;", " "),
                               ("&middot;", "\u{00B7}"), ("&amp;", "&")] {
            s = s.replacingOccurrences(of: entity, with: char)
        }
        return s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }

    static let siteText = text(site)

    /// The part of `html` from the first `start` to the next `end` after it.
    static func slice(_ html: String, from start: String, to end: String) -> String {
        guard let a = html.range(of: start) else { return "" }
        let rest = html[a.lowerBound...]
        guard let b = rest.range(of: end, range: rest.index(after: rest.startIndex)..<rest.endIndex) else {
            return String(rest)
        }
        return String(rest[..<b.lowerBound])
    }

    static func index(_ needle: String, in s: String) -> Int? {
        s.range(of: needle).map { s.distance(from: s.startIndex, to: $0.lowerBound) }
    }

    static let featuresURL = "https://github.com/tailamphat/visor/blob/main/docs/features.md"

    @Test func readmeHasEveryPillarHighlightAndTrust() {
        for p in Featured.pillars {
            #expect(Self.readme.contains(p.title), "README misses pillar \(p.title)")
            #expect(Self.readme.contains(p.readme), "README misses \(p.readme)")
        }
        for h in Featured.highlights {
            #expect(Self.readme.contains("\(h.name): \(h.readme)"), "README misses \(h.name): \(h.readme)")
        }
        #expect(Self.readme.contains(Featured.trust.readme))
    }

    @Test func readmeTopIsInOrder() throws {
        let r = Self.readme
        let marks = ["demo-approval.gif", Featured.pillars[0].title, "Also",
                     Featured.highlights[0].name, Featured.trust.readme, "All 30+ features", "## Requirements"]
        let at = try marks.map { try #require(Self.index($0, in: r), "README misses \($0)") }
        #expect(at == at.sorted(), "README top out of order: \(zip(marks, at).map { "\($0.0)@\($0.1)" })")
        let line = r.components(separatedBy: "\n").first { $0.contains("All 30+ features") } ?? ""
        #expect(line.contains("](docs/features.md)"))
    }

    @Test func readmeHasNoFeaturesList() {
        let lines = Self.readmeRaw.components(separatedBy: "\n")
        #expect(!lines.contains("## Features"))
        #expect(lines.contains("## Privacy"))
    }

    @Test func siteHasEveryPillarChipAndHighlight() {
        let t = Self.siteText
        for p in Featured.pillars {
            #expect(t.contains(p.title), "site misses pillar \(p.title)")
            #expect(t.contains(p.website), "site misses \(p.website)")
        }
        for chip in Featured.trust.chips { #expect(t.contains(chip), "site misses chip \(chip)") }
        for h in Featured.highlights {
            #expect(t.contains(h.websiteTitle), "site misses \(h.websiteTitle)")
            #expect(t.contains(h.website), "site misses \(h.website)")
        }
    }

    @Test func siteHeroNamesPillarsUnderTheBrewLine() throws {
        let pitch = Self.slice(Self.site, from: "<div class=\"pitch\"", to: "<aside class=\"dock\"")
        let brew = try #require(Self.index("brew install --cask", in: pitch))
        for p in Featured.pillars {
            let at = try #require(Self.index(p.title, in: pitch), "hero misses \(p.title)")
            #expect(at > brew)
        }
        let pitchText = Self.text(pitch)
        for chip in Featured.trust.chips { #expect(pitchText.contains(chip), "hero misses chip \(chip)") }
    }

    @Test func siteWhyGridIsTheSixInOrder() {
        let why = Self.slice(Self.site, from: "<section class=\"why\"", to: "</section>")
        let titles = why.components(separatedBy: "<h3>").dropFirst().map {
            Self.text(String($0.prefix { $0 != "<" })).trimmingCharacters(in: .whitespaces)
        }
        #expect(titles == Featured.highlights.map(\.websiteTitle))
        #expect(why.contains("\(Self.featuresURL)#while-you-were-away"))
        #expect(why.contains("\(Self.featuresURL)#key-spotted"))
    }

    @Test func siteKeepsTwentyStoriesPillarsFirst() throws {
        let s = Self.site
        #expect(s.components(separatedBy: "<section class=\"feat\"").count - 1 == 20)
        func at(_ panel: String) throws -> Int {
            try #require(Self.index("<section class=\"feat\" data-panel=\"\(panel)\"", in: s), "no \(panel) story")
        }
        // Each pillar story leads its chapter: approval then the agents list open Agents, usage opens Usage.
        func firstStories(after chapter: String, _ n: Int) throws -> [String] {
            let start = try #require(s.range(of: "<section class=\"chap\" id=\"\(chapter)\""))
            let rest = String(s[start.upperBound...])
            return rest.components(separatedBy: "<section class=\"feat\" data-panel=\"").dropFirst().prefix(n)
                .map { String($0.prefix { $0 != "\"" }) }
        }
        #expect(try firstStories(after: "tab-agents", 2) == ["approval", "agents"])
        #expect(try firstStories(after: "tab-usage", 1) == ["usage"])
        for later in ["summary", "helpers", "clash", "stuck", "handoff", "tools", "mcp", "office"] {
            #expect(try at("agents") < at(later), "agents list after \(later)")
        }
        for later in ["incident", "radar", "tokens"] {
            #expect(try at("usage") < at(later), "usage after \(later)")
        }
    }

    @Test func siteWhatsNewIsLastTwoReleases() {
        let new = Self.slice(Self.site, from: "<section id=\"new\"", to: "</section>")
        #expect(new.components(separatedBy: "<li>").count - 1 == 9)
        #expect(new.contains("https://github.com/tailamphat/visor/releases"))
    }

    @Test func turnSummaryStoryRenamed() {
        #expect(Self.site.contains("<h2>See what it just did</h2>"))
        #expect(!Self.site.contains("See what it did while you were away"))
    }
}
