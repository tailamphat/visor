import SwiftUI
import VisorCore

/// The Harness line under the MCP line: "Harness · 41k before your first word · 3 tips".
/// A click opens `HarnessList` under it. Same shape as `MCPLine`.
struct HarnessLine: View {
    let model: AppModel
    let summary: HarnessSummary?
    static let height: CGFloat = MCPLine.height

    /// After "Harness ·": the X-ray's detail and the tips not yet seen today.
    private var detail: String {
        [summary?.detail, model.tips?.lineSuffix].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        Button { model.harnessOpen.toggle() } label: {
            HStack(spacing: DS.Space.sm) {
                Text("Harness").fontWeight(.semibold).foregroundStyle(Theme.textPrimary)
                if !detail.isEmpty {
                    Text("·").foregroundStyle(Theme.textMuted)
                    Text(detail).foregroundStyle(Theme.textSecondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: DS.Space.sm)
                Image(systemName: model.harnessOpen ? "chevron.down" : "chevron.right")
                    .font(DS.font(.xs, .semibold)).foregroundStyle(Theme.textMuted)
            }
            .font(DS.font(.base))
            .padding(.horizontal, DS.Space.lg)
            .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).fill(DS.Fill.faint))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(model.harnessOpen ? "Hide the harness X-ray"
                                : "What each Claude Code session carried before your first prompt")
    }
}

/// The tips first (what to change), then one row per Claude Code session: project, a bar
/// of its harness split into parts (one scale for all rows), the exact total, and the
/// key; then the skills of one project. Every row has a fixed height (`TipsPanel`,
/// `HarnessSummary`), counted in `HarnessSection.height`.
struct HarnessList: View {
    let model: AppModel
    let summary: HarnessSummary?
    let tips: TipsPanel?
    private static let nameWidth: CGFloat = 96
    private static let totalWidth: CGFloat = 40

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.none) {
            if let tips, !tips.rows.isEmpty { TipsRows(model: model, panel: tips) }
            if let summary {
                sessions(summary)
                    .padding(.top, tips?.rows.isEmpty == false ? CGFloat(TipsPanel.sectionGap) : 0)
            }
            if let skills = tips?.skills, summary != nil {
                SkillRows(section: skills).padding(.top, CGFloat(TipsPanel.sectionGap))
            }
        }
        .padding(.horizontal, DS.Space.lg)
        .padding(.vertical, DS.Space.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).fill(Theme.raised))
    }

    /// The session bars and their key. A click on a row shows that session's skills.
    @ViewBuilder private func sessions(_ summary: HarnessSummary) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.none) {
            SectionHeader("Before your first word · parts about")
                .frame(height: CGFloat(HarnessSummary.headerHeight))
            ForEach(summary.rows) { row in
                let selected = row.id == tips?.skills?.session
                Button { model.tipsSelect?(row.id) } label: {
                HStack(spacing: DS.Space.md) {
                    Text(row.project).font(DS.font(.base, .semibold)).foregroundStyle(Theme.textPrimary)
                        .lineLimit(1).truncationMode(.middle)
                        .frame(width: Self.nameWidth, alignment: .leading)
                    GeometryReader { box in bar(row).frame(width: box.size.width * row.scale, alignment: .leading) }
                        .frame(height: DS.Size.bar)
                    Text(HarnessSummary.short(row.total)).font(DS.font(.base, .semibold).monospacedDigit())
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: Self.totalWidth, alignment: .trailing)
                }
                .frame(height: CGFloat(HarnessSummary.rowHeight))
                // The row whose skills show below is lit, a little wider than its text.
                .background(RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
                    .fill(selected && tips?.skills != nil ? DS.Fill.faint : Color.clear)
                    .padding(.horizontal, -DS.Space.xs))
                .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Show skills in \(row.project)")
                .help(row.help + (tips?.skills != nil ? "\nClick to show its skills" : ""))
            }
            if summary.more > 0 {
                Text("+\(summary.more) more").font(DS.font(.sm)).foregroundStyle(Theme.textMuted)
                    .frame(height: CGFloat(HarnessSummary.moreHeight))
            }
            key.frame(height: CGFloat(HarnessSummary.keyHeight))
        }
    }

    /// The parts side by side, each as wide as its share of the total.
    private func bar(_ row: HarnessRow) -> some View {
        GeometryReader { box in
            let gaps = CGFloat(max(0, row.parts.count - 1)) * DS.Space.hair
            let width = max(0, box.size.width - gaps)
            HStack(spacing: DS.Space.hair) {
                ForEach(row.parts, id: \.kind) { part in
                    Rectangle().fill(Self.color(part.kind))
                        .frame(width: width * CGFloat(part.share))
                }
            }
        }
        .clipShape(Capsule())
    }

    private var key: some View {
        HStack(spacing: DS.Space.lg) {
            ForEach(Self.keyItems, id: \.1) { kind, title in
                HStack(spacing: DS.Space.xs) {
                    RoundedRectangle(cornerRadius: DS.Radius.xs, style: .continuous).fill(Self.color(kind))
                        .frame(width: 7, height: 7)
                    Text(title)
                }
            }
        }
        .font(DS.font(.sm)).foregroundStyle(Theme.textMuted).lineLimit(1)
    }

    private static let keyItems: [(HarnessPart.Kind, String)] = [
        (.systemAndTools, "system + tools"), (.mcp, "MCP"), (.instructions, "CLAUDE.md + memory"),
        (.skills, "skills"), (.prompt, "your prompt"),
    ]

    static func color(_ kind: HarnessPart.Kind) -> Color {
        switch kind {
        case .systemAndTools: return Theme.question
        case .mcp: return DS.Palette.violet
        case .instructions: return Theme.claude
        case .skills: return DS.Palette.mint
        case .prompt: return Theme.deemphasis
        }
    }
}

/// "Tips · 7", then per tip: the agent's mark, the title (it carries the number), Got it
/// and x; under it "web-shop · <next step>" on one or two lines. At most five until
/// "+N more" opens the rest in place ("Show fewer" folds them).
struct TipsRows: View {
    let model: AppModel
    let panel: TipsPanel

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.none) {
            SectionHeader("Tips · \(panel.count)").frame(height: CGFloat(TipsPanel.headerHeight))
            ForEach(panel.shown(expanded: model.tipsExpanded)) { row in
                VStack(alignment: .leading, spacing: CGFloat(TipsPanel.tipSpacing)) {
                    HStack(spacing: DS.Space.sm) {
                        AgentMark(agent: row.agentName, size: 11)
                        // Only the name gives way: the measured part after it stays whole.
                        HStack(spacing: DS.Space.none) {
                            Text(row.tip.lead).lineLimit(1).truncationMode(.tail)
                            Text(row.tip.titleRest).lineLimit(1).fixedSize()
                        }
                        .font(DS.font(.base, .semibold)).foregroundStyle(Theme.textPrimary)
                        .help(row.tip.fullTitle)
                        Spacer(minLength: DS.Space.xs)
                        Button("Got it") { model.tipGotIt?(row.tip) }
                            .buttonStyle(CardButton(.secondary))
                            .fixedSize()  // the title gives way, never the buttons
                            .help("Hide this tip for 7 days")
                        DismissButton(help: "Turn off tips like this for good") { model.tipOff?(row.tip.kind) }
                    }
                    .frame(height: CGFloat(TipsPanel.tipTitle))
                    (Text(row.project).foregroundStyle(Theme.textMuted) + Text(" · " + row.tip.step).foregroundStyle(Theme.textSecondary))
                        .font(DS.font(.sm))
                        .lineLimit(row.stepLines).truncationMode(.tail)
                        .padding(.leading, 11 + DS.Space.sm)
                        .frame(height: CGFloat(TipsPanel.tipStep) * CGFloat(row.stepLines), alignment: .topLeading)
                        .help(row.tip.step)
                }
                .frame(height: CGFloat(row.height))
            }
            if panel.more > 0 {
                Button {
                    model.tipsExpanded.toggle()
                } label: {
                    Text(model.tipsExpanded ? "Show fewer" : "+\(panel.more) more")
                        .font(DS.font(.sm, .semibold)).foregroundStyle(Theme.question)
                        .frame(height: CGFloat(TipsPanel.moreHeight))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(model.tipsExpanded ? "Show the first \(TipsPanel.maxTips) tips" : "Show every tip")
            }
        }
    }
}

/// "Skills in web-shop · 9", then the largest listings: name, bar, tokens, and a fault
/// badge or how often it ran here in 30 days.
struct SkillRows: View {
    let section: SkillSection
    private static let nameWidth: CGFloat = 112
    private static let tokensWidth: CGFloat = 40
    private static let labelWidth: CGFloat = 92

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.none) {
            SectionHeader("Skills in \(section.projectName) · \(section.count)").frame(height: CGFloat(TipsPanel.headerHeight))
            ForEach(section.rows) { line in
                HStack(spacing: DS.Space.md) {
                    Text(line.name).font(DS.font(.base)).foregroundStyle(Theme.textPrimary)
                        .lineLimit(1).truncationMode(.middle)
                        .frame(width: Self.nameWidth, alignment: .leading)
                    GeometryReader { box in
                        ZStack(alignment: .leading) {
                            Capsule().fill(DS.Fill.subtle)
                            Capsule().fill(HarnessList.color(.skills)).frame(width: box.size.width * line.scale)
                        }
                    }
                    .frame(height: DS.Size.bar)
                    Text(HarnessSummary.short(line.tokens)).font(DS.font(.base).monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: Self.tokensWidth, alignment: .trailing)
                    Group {
                        if line.label.flagged { Badge(line.label.text) }
                        else { Text(line.label.text).font(DS.font(.sm)).foregroundStyle(Theme.textMuted) }
                    }
                    .lineLimit(1)
                    .frame(width: Self.labelWidth, alignment: .leading)
                }
                .frame(height: CGFloat(TipsPanel.skillRowHeight))
                .contentShape(Rectangle())
                .help(line.help)
            }
            if section.more > 0 {
                Text("+\(section.more) more").font(DS.font(.sm)).foregroundStyle(Theme.textMuted)
                    .frame(height: CGFloat(TipsPanel.moreHeight))
            }
        }
    }
}

/// The line and, when open, the list: under the MCP line at the end of the Agents list.
/// Shows with an X-ray, or with tips alone (a Copilot project, no Claude session yet).
struct HarnessSection: View {
    let model: AppModel

    var body: some View {
        if model.harness != nil || model.tips != nil {
            HarnessLine(model: model, summary: model.harness)
            if model.harnessOpen { HarnessList(model: model, summary: model.harness, tips: model.tips) }
        }
    }

    /// The height it adds to the Agents panel, gaps included: every row of the open list.
    static func height(_ model: AppModel) -> CGFloat {
        guard model.harness != nil || model.tips != nil else { return 0 }
        return 6 + HarnessLine.height + (model.harnessOpen ? 6 + listHeight(model) : 0)
    }

    static func listHeight(_ model: AppModel) -> CGFloat {
        let tips = model.tips
        let tipsHeight = tips?.tipsHeight(expanded: model.tipsExpanded) ?? 0
        guard let summary = model.harness else { return 2 * DS.Space.sm + CGFloat(tipsHeight) }
        // `listHeight` already holds the list's padding (12) and no advice (none is passed).
        let gap = tipsHeight > 0 ? TipsPanel.sectionGap : 0
        return CGFloat(summary.listHeight + tipsHeight + gap + (tips?.skillsHeight ?? 0))
    }
}
