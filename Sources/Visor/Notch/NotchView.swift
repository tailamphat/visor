import VisorCore
import SwiftUI

private typealias Spec = DesignComponents

/// Sizes shared by the view and the window controller's hover hit-testing.
@MainActor
struct NotchLayout {
    var notch: CGSize

    /// Each side of the closed notch: what it shows, as measured by the view,
    /// with the same inset to the notch and to its outer edge.
    func leftEar(_ model: AppModel) -> CGFloat { CGFloat(NotchEars.width(content: Double(model.leftEarContent))) }
    func rightEar(_ model: AppModel) -> CGFloat { CGFloat(NotchEars.width(content: Double(model.rightEarContent))) }

    /// Moves the closed shape sideways when its ears differ, keeping the notch covered.
    func shift(_ model: AppModel) -> CGFloat {
        // Open, the panel stays centred: every header has the same three slots each side.
        if model.expanded { return 0 }
        guard showsEars(model) else { return 0 }
        return CGFloat(NotchEars.shift(left: Double(leftEar(model)), right: Double(rightEar(model))))
    }

    /// The open panel's width for every tab (four 24 pt tabs fit left of the
    /// camera), approvals included.
    static let width: CGFloat = 460
    static let expandedSize = CGSize(width: width, height: 200)
    /// Approvals: the usual width; taller when the "Always allow" link shows under the buttons.
    static let approvalSize = CGSize(width: width, height: 193)
    static let approvalAlwaysExtra: CGFloat = 25
    static let musicSize = CGSize(width: width, height: 182)
    static let nothingPlayingHeight: CGFloat = 150
    /// The compact Now Playing row: artwork beside title and controls.
    static let compactMusicContent: CGFloat = 70
    /// The "limit is back" card: a title row and one meter.
    static let limitBackContent: CGFloat = 70
    static let clipboardSize = CGSize(width: width, height: 240)
    /// Usage with Copilot below Claude.
    static let usageWithCopilotSize = CGSize(width: width, height: 312)
    /// Usage with Antigravity or OpenCode in the provider column; the tallest panel.
    static let usageWithAntigravitySize = CGSize(width: width, height: 450)
    /// Connected accounts: a row per tool.
    static let accountsSize = CGSize(width: width, height: 272)
    /// The longest the Agents list grows before it scrolls.
    static let listMaxHeight: CGFloat = 402
    /// The Agents tab's empty message under its cards.
    static let emptyAgentsContent: CGFloat = 110
    /// The window is a little larger than the biggest panel, room for the shadow.
    static let windowSize = CGSize(width: 620, height: 480)

    func flare(expanded: Bool) -> CGFloat { expanded ? 12 : 6 }

    /// Room from an open panel's edges to its content and header, on every tab.
    static let inset = CGFloat(NotchEars.panelInset)
    /// Between the header and the content.
    static let contentTop: CGFloat = 8

    /// A panel just tall enough for content of this height, with the same room below it.
    func fitting(_ content: CGFloat) -> CGFloat { notch.height + Self.contentTop + content + Self.inset }

    /// Everything in the Agents panel besides the cards, as the view shows it: the banners
    /// above the list (one each, as `AgentsView` shows the first), the MCP and Harness lines
    /// with their open lists, the Connect button and an open helpers list. A new banner or
    /// line in `AgentsView` is added here too.
    static func agentsExtras(_ model: AppModel) -> AgentsPanelExtras {
        var banners: CGFloat = 0
        if !model.keyAlerts.isEmpty { banners += KeyBanner.height + 6 }  // a key spotted in a session
        if let away = model.away { banners += AwayRecapBanner.height(for: away) + 6 }  // what changed while locked
        if !model.clashes.isEmpty { banners += ClashBanner.height + 6 }  // two agents on one file
        if !model.stuck.isEmpty { banners += StuckBanner.height + 6 }  // an agent going round in circles
        if let handoff = model.handoff { banners += HandoffBanner.height(for: handoff) + 6 }  // a Claude limit running out
        banners += MCPSection.height(model)  // the MCP line, and its server list when open
        banners += HarnessSection.height(model)  // the Harness line, and its X-ray list when open
        let helpers = AgentsView.openHelpers(model)  // a session's subagents, under its card
        return AgentsPanelExtras(banners: Double(banners), connect: !model.hooksInstalled, helpers: helpers?.id,
                                 helpersHeight: helpers.map { Double(HelpersList.height(for: $0, model: model)) + 6 } ?? 0)
    }

    /// The full welcome's content room: its own 260 pt, less only when the tallest
    /// panel can't hold it under this notch (then its trust line gives way first).
    /// The window is a fixed 480 pt at the top of the screen, so the screen never
    /// cuts a panel; `listMaxHeight` is the one bound, as for Agents and Plugins.
    /// With today's notches (32 to 38 pt) the room is always the full 260.
    var welcomeRoom: CGFloat {
        CGFloat(Featured.Welcome.room(notch: Double(notch.height), contentTop: Double(Self.contentTop),
                                      inset: Double(Self.inset), maxPanel: Double(Self.listMaxHeight)))
    }

    /// The content height the Agents list may take before the panel stops growing.
    var agentsMaxContent: Double { Double(Self.listMaxHeight - notch.height - Self.contentTop - Self.inset) }

    /// One digest per input, shared by the panel's size and the list.
    private static let agentsMemo = AgentsPanel.Memo()

    /// The one Agents digest the panel's size and the list both use: the list folds whole
    /// rows when the cards, with everything around them, would pass the tallest panel.
    func agentsDigest(_ model: AppModel, extras: AgentsPanelExtras? = nil) -> AgentsDigest {
        Self.agentsMemo.digest(sessions: model.board.sessions, maxContent: agentsMaxContent, extras: extras ?? Self.agentsExtras(model))
    }

    func size(for model: AppModel) -> CGSize {
        if model.expanded {
            if let first = model.approvals.first {
                return CGSize(width: Self.approvalSize.width,
                              height: Self.approvalSize.height + (first.alwaysAllowLabel == nil ? 0 : Self.approvalAlwaysExtra))
            }
            if model.welcome {
                // The short hello keeps its 112 pt; the full welcome takes its room, up to 260 pt.
                return CGSize(width: Self.width, height: fitting(model.welcomeBrief ? WelcomeView.briefHeight : welcomeRoom))
            }
            if model.summary != nil { return CGSize(width: Self.width, height: fitting(TurnSummaryView.height)) }
            if model.limitBack != nil { return CGSize(width: Self.expandedSize.width, height: fitting(Self.limitBackContent)) }
            if model.narrowMusic {
                // Narrow: just wide enough for the header's three slots each side.
                let width = CGFloat(NotchEars.musicWidth(notch: Double(notch.width), tabsRight: 3))
                return CGSize(width: width, height: model.compactMusic ? fitting(Self.compactMusicContent) : Self.musicSize.height)
            }
            if model.tab == .usage && model.showAccounts { return Self.accountsSize }
            if model.tab == .usage && model.showsTokens { return CGSize(width: Self.expandedSize.width, height: fitting(TokensView.height)) }
            if model.tab == .usage {
                // Plan limits sit under a bar with the switch to Tokens.
                let bar = UsageBar.height + UsageBar.gap
                // The gap between tools is a little more than the old 20pt.
                // Plus a line under each tool whose provider has an incident.
                let dividers = CGFloat(max(0, model.usageSections.count - 1)) * UsageView.toolGapExtra
                    + CGFloat(model.incidents.count) * (IncidentLine.height + 8)
                    + RadarSection.height(model.releaseOffers)
                // No taller than the tallest panel the window has room for; past that, the list scrolls.
                func taller(_ size: CGSize) -> CGSize {
                    CGSize(width: size.width, height: min(size.height + bar + dividers, Self.usageWithAntigravitySize.height + bar))
                }
                if model.shows(.antigravity) && model.hasContent(.antigravity) {
                    return taller(Self.usageWithAntigravitySize)
                }
                if model.shows(.openCode) && model.hasContent(.openCode) {
                    return taller(Self.usageWithAntigravitySize)
                }
                if model.shows(.copilot) && !model.copilot.isEmpty { return taller(Self.usageWithCopilotSize) }
                return taller(Self.expandedSize)
            }
            if model.tab == .clipboard { return Self.clipboardSize }
            if model.tab == .plugins {
                let content = model.pluginsContentHeight > 0 ? model.pluginsContentHeight + PluginsView.footer : PluginsView.estimate(model.plugins)
                return CGSize(width: Self.expandedSize.width, height: min(Self.listMaxHeight, fitting(content)))
            }
            if model.showsOffice {
                // The room runs to the panel's bottom edge: no room below it.
                return CGSize(width: Self.expandedSize.width,
                              height: notch.height + Self.contentTop + OfficeView.height(for: model.board.sessions))
            }
            if model.tab == .agents && !model.board.sessions.isEmpty {
                // Grow with the list: a header per agent group and rows of two cards; past the room, fold whole rows.
                let extras = Self.agentsExtras(model)
                let digest = agentsDigest(model, extras: extras)
                let content = CGFloat(AgentsPanel.contentHeight(digest: digest, extras: extras, showAll: model.agentsShowAll))
                return CGSize(width: Self.expandedSize.width, height: min(Self.listMaxHeight, fitting(content)))
            }
            if model.tab == .agents {
                // No sessions left: room for the cards above the empty message, so none is cut.
                let banners = CGFloat(Self.agentsExtras(model).banners)
                return CGSize(width: Self.expandedSize.width,
                              height: min(Self.listMaxHeight, max(Self.expandedSize.height, fitting(banners + Self.emptyAgentsContent))))
            }
            // Nothing playing: a little shorter than the other panels, it's only a message.
            if model.tab == .music && model.nowPlaying == nil { return CGSize(width: Self.width, height: Self.nothingPlayingHeight) }
            return model.tab == .music && model.nowPlaying != nil ? Self.musicSize : Self.expandedSize
        }
        let ears = showsEars(model) ? leftEar(model) + rightEar(model) : 0
        return CGSize(width: notch.width + ears + 2 * flare(expanded: false), height: notch.height)
    }

    func showsEars(_ model: AppModel) -> Bool {
        model.hasActivity || model.isPlaying || model.peek != nil || !model.pluginBadges.isEmpty || model.keepingAwake
    }
}

struct NotchView: View {
    @Bindable var model: AppModel
    let layout: NotchLayout

    var body: some View {
        let size = layout.size(for: model)
        let flare = layout.flare(expanded: model.expanded)
        let shape = NotchShape(top: flare, bottom: model.expanded ? 24 : 9)
        ZStack(alignment: .top) {
            if model.expanded {
                ExpandedView(model: model, layout: layout)
                    .padding(.horizontal, flare)
                    .transition(.opacity.animation(.easeOut(duration: 0.12)))
            } else {
                CollapsedView(model: model, layout: layout)
                    .padding(.horizontal, flare)
                    .transition(.opacity.animation(.easeOut(duration: 0.1)))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .background(alignment: .bottom) {
            // Local builds only, open only: a faint drafting grid behind the content.
            if model.expanded && LocalBuild.look.panelGrid {
                BlueprintGrid().transition(.opacity)
            }
        }
        .background {
            // Approvals: a soft mint glow from the top-left corner, matching the buttons.
            if model.expanded && model.showsCard {
                RadialGradient(colors: [DS.Palette.mint.opacity(DS.Fill.Opacity.strong), .clear],
                               center: .topLeading, startRadius: 0, endRadius: 380)
                    .transition(.opacity)
            }
        }
        .background {
            // Music: blurred artwork behind a dark shade, lit by the artwork colour.
            if model.showsMusic, let backdrop = model.artworkBackdrop {
                ZStack {
                    Image(nsImage: backdrop).resizable().aspectRatio(contentMode: .fill).opacity(Spec.Backdrop.artwork)
                    LinearGradient(colors: [Theme.surface.opacity(Spec.Backdrop.shadeTop), Theme.surface.opacity(Spec.Backdrop.shadeBottom)],
                                   startPoint: .top, endPoint: .bottom)
                    if let tint = model.artworkTint {
                        RadialGradient(colors: [Color(nsColor: tint).opacity(Spec.Backdrop.tint), .clear],
                                       center: UnitPoint(x: 0.15, y: 0.7), startRadius: 0, endRadius: 300)
                    }
                }
                .transition(.opacity)
            }
        }
        .background(Theme.surface)
        .animation(.easeOut(duration: 0.4), value: model.artworkBackdrop)
        .clipShape(shape)
        .dsShadow(.panel, shown: model.expanded)
        .offset(x: layout.shift(model))
        .animation(Theme.spring, value: model.expanded)
        .animation(Theme.spring, value: size)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        .environment(\.providerIncidents, model.incidents)
    }
}

/// A local build's drafting grid: the cached tile repeated along the panel's
/// bottom, fading out upward. Static, so it costs nothing while the panel sits open.
struct BlueprintGrid: View {
    var body: some View {
        Image(nsImage: LocalBuild.gridTile)
            .resizable(resizingMode: .tile)
            .frame(maxWidth: .infinity)
            .frame(height: CGFloat(DesignComponents.Blueprint.height))
            .mask(LinearGradient(colors: [Theme.surface, .clear], startPoint: .bottom, endPoint: .top))
            .allowsHitTesting(false)
    }
}

// MARK: Collapsed

/// The notch at rest: invisible on a notched screen, with small "ears" either
/// side when agents are busy or music plays.
struct CollapsedView: View {
    let model: AppModel
    let layout: NotchLayout

    /// The equalizer's colours, made once: white on the artwork's corner without
    /// an artwork tint, secondary text on its own.
    private static let barsColor = NSColor(Theme.textPrimary)
    private static let idleBarsColor = NSColor(Theme.textSecondary)

    var body: some View {
        HStack(spacing: 0) {
            if layout.showsEars(model) {
                // Each side is sized from its measured content, so whatever it
                // shows has the same gap to the notch and to the outer edge.
                let gap = CGFloat(NotchEars.inset)
                measured(left) { model.leftEarContent = $0 }
                    .padding(.trailing, gap).frame(width: layout.leftEar(model), alignment: .trailing)
                Spacer(minLength: layout.notch.width)
                measured(right) { model.rightEarContent = $0 }
                    .padding(.leading, gap).frame(width: layout.rightEar(model), alignment: .leading)
            }
        }
        .frame(height: layout.notch.height)
    }

    /// The content at its own width, reported whenever it changes (0 when empty).
    private func measured<Content: View>(_ content: Content, _ report: @escaping (CGFloat) -> Void) -> some View {
        ZStack {
            Color.clear.frame(width: 0, height: 0)
            content
        }
        .fixedSize()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { report($0) }
    }

    /// Whose badge a peek shows, and its hover text.
    private static func describe(_ peek: Peek) -> (agent: String, help: String) {
        switch peek {
        case .done(let turn):
            let detail = [turn.project, turn.durationText].compactMap { $0 }.joined(separator: " · ")
            return (turn.agent, "\(turn.agent) finished" + (detail.isEmpty ? "" : ": " + detail))
        case .answered(let agent):
            return (agent, "\(agent): answered")
        case .plugin(_, let news):
            return ("", news.subtitle.isEmpty ? news.title : news.title + ": " + news.subtitle)
        case .clash(let clash):
            return (clash.agents[0], "\(clash.agents.joined(separator: " and ")) both edited \(KeyShapes.redactedOnce(clash.path))")
        case .stuck(let stuck):
            return (stuck.agent, "\(stuck.agent): \(stuck.label) \(stuck.long)")
        case .helperFailed(let failure):
            return (failure.agent, "\(failure.agent): " + failure.names.joined(separator: ", ") + (failure.names.count == 1 ? " helper failed" : " failed"))
        case .handoff(let handoff):
            return ("Claude Code", "Claude \(handoff.limitTitle) limit " + (handoff.runsOutAt == nil ? "is out; " : "runs out soon; ")
                    + handoff.targets.map(\.agent).joined(separator: ", ") + " can take over")
        case .status(let agent, let incident):
            return (agent, incident.title)
        case .away(let away):
            return (away.top?.agent ?? "", "\(away.count) " + (away.count == 1 ? "change" : "changes") + " while you were away · \(away.minutes) min")
        case .mode(let agent):
            return (agent, "\(agent) runs with permissions off: it asks nothing")
        case .key(let alert):
            return (alert.agent, KeyNotice.hover(alert))
        case .model(let change):
            return (change.agent, ModelLabel.hover(agent: change.agent, project: change.project, from: change.from, to: change.to))
        case .release(let update):
            let changes = update.changes.isEmpty ? "" : ": " + update.changes.joined(separator: " · ")
            return (update.name, "\(update.name) \(update.latest) (you have \(update.installed))" + changes)
        }
    }

    @ViewBuilder private var left: some View {
        if let peek = model.peek, case .plugin(let icon, let news) = peek {
            Image(systemName: news.icon ?? icon)
                .font(DS.font(.lg, .semibold))
                .foregroundStyle(PluginStyle.color(news.state))
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .status(_, let incident) = peek {
            Circle().fill(IncidentLine.color(incident)).frame(width: 9, height: 9)
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .release(let update) = peek {
            // The tool's mark with a blue up arrow on its corner.
            AgentMark(agent: update.name, size: 16)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(DS.font(.xs, .semibold))
                        .foregroundStyle(Theme.textPrimary, Theme.accent)
                        .background(Circle().fill(Theme.surface).padding(-1.5))
                        .offset(x: 5, y: 4)
                }
                // Counts the badge reaching past the corner.
                .padding(.trailing, 5)
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .stuck(let stuck) = peek {
            // The agent's mark with a coral loop on its corner.
            AgentMark(agent: stuck.agent, size: 16)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                        .font(DS.font(.xs, .semibold))
                        .foregroundStyle(Theme.surface, Theme.stuck)
                        .background(Circle().fill(Theme.surface).padding(-1.5))
                        .offset(x: 5, y: 4)
                }
                // Counts the badge reaching past the corner.
                .padding(.trailing, 5)
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .handoff = peek {
            // Claude's mark with an amber arrow on its corner: hand the task on.
            AgentMark(agent: "Claude Code", size: 16)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(DS.font(.xs, .semibold))
                        .foregroundStyle(Theme.surface, Theme.warning)
                        .background(Circle().fill(Theme.surface).padding(-1.5))
                        .offset(x: 5, y: 4)
                }
                // Counts the badge reaching past the corner.
                .padding(.trailing, 5)
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .helperFailed(let failure) = peek {
            // The agent's mark with a red "!" on its corner: one of its helpers failed.
            AgentMark(agent: failure.agent, size: 16)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(DS.font(.xs, .semibold))
                        .foregroundStyle(Theme.textPrimary, Theme.critical)
                        .background(Circle().fill(Theme.surface).padding(-1.5))
                        .offset(x: 5, y: 4)
                }
                // Counts the badge reaching past the corner.
                .padding(.trailing, 5)
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .away(let away) = peek, let top = away.top {
            // The top item's mark with the count on its corner, tinted by what it is.
            // Laid out beside the mark (not overlaid), so the side is measured to
            // the badge's real edge whatever the count's width.
            HStack(alignment: .bottom, spacing: -AwayCountBadge.overlap) {
                AgentMark(agent: top.agent, size: 16)
                AwayCountBadge(count: away.count, kind: top.kind).offset(y: 4)
            }
            .padding(.trailing, AwayCountBadge.margin)
            .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .mode(let agent) = peek {
            // The agent's mark with a violet "no entry" on its corner: permissions are off.
            AgentMark(agent: agent, size: 16)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "nosign")
                        .font(DS.font(.xs, .semibold))
                        .foregroundStyle(DS.Palette.violet)
                        .background(Circle().fill(Theme.surface).padding(-1.5))
                        .offset(x: 5, y: 4)
                }
                // Counts the badge reaching past the corner.
                .padding(.trailing, 5)
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .model(let change) = peek {
            // The agent's mark alone: the text on the right says what changed.
            AgentMark(agent: change.agent, size: 16)
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .key(let alert) = peek {
            // The agent's mark with a red "!" on its corner: a key is in the session.
            AgentMark(agent: alert.agent, size: 16)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(DS.font(.xs, .semibold))
                        .foregroundStyle(Theme.textPrimary, Theme.critical)
                        .background(Circle().fill(Theme.surface).padding(-1.5))
                        .offset(x: 5, y: 4)
                }
                // Counts the badge reaching past the corner.
                .padding(.trailing, 5)
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .clash(let clash) = peek {
            // Both agents' marks with an orange ⇄ between them.
            HStack(spacing: 5) {
                AgentMark(agent: clash.agents[0], size: 14)
                ClashBadge()
                AgentMark(agent: clash.agents[1], size: 14)
            }
            .help(Self.describe(peek).help)
        } else if let peek = model.peek {
            // The agent's mark with a green ✓ on its corner, like the "?" and
            // "!" badges on the right; the project and time are in the hover text.
            let (agent, help) = Self.describe(peek)
            AgentMark(agent: agent, size: 16)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(DS.font(.xs, .semibold))
                        .foregroundStyle(Theme.textPrimary, Theme.good)
                        .background(RoundedRectangle(cornerRadius: DS.Radius.xs, style: .continuous).fill(Theme.surface).padding(-1.5))
                        .offset(x: 5, y: 4)
                }
                // Counts the badge reaching past the corner.
                .padding(.trailing, 5)
                .help(help)
        } else if model.hasActivity {
            HStack(spacing: 6) {
                AgentBadge(board: model.board, approvals: Set(model.approvals.map { AgentBoard.agentName($0.provider) }))
                if model.keepingAwake { awakeSign }
            }
        } else if model.keepingAwake && !model.isPlaying {
            awakeSign
        } else if model.isPlaying {
            Artwork(image: model.artwork, size: 20, corner: DS.Radius.sm)
        }
    }

    /// Visor is holding off sleep: a small filled cup, so you know why the Mac stays awake.
    private var awakeSign: some View {
        Image(systemName: "cup.and.saucer.fill").font(DS.font(.sm, .semibold)).foregroundStyle(Theme.awake)
            .help("Keeping your Mac awake")
    }

    @ViewBuilder private var right: some View {
        if let peek = model.peek, case .status(let agent, _) = peek {
            Text("\(IncidentLine.name(agent)) is having issues")
                .font(DS.font(.base, .medium)).foregroundStyle(Theme.textSecondary).lineLimit(1).fixedSize()
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .release(let update) = peek {
            Text("\(update.latest.description) out")
                .font(DS.font(.base, .medium).monospacedDigit()).foregroundStyle(Theme.textSecondary).lineLimit(1).fixedSize()
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .stuck(let stuck) = peek {
            Text(stuck.short)
                .font(DS.font(.base, .medium).monospacedDigit()).foregroundStyle(Theme.textSecondary).lineLimit(1).fixedSize()
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .handoff(let handoff) = peek {
            Text("\(handoff.targets.first?.agent ?? "Another agent") has room")
                .font(DS.font(.base, .medium)).foregroundStyle(Theme.textSecondary).lineLimit(1).fixedSize()
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .helperFailed(let failure) = peek {
            Text(failure.text)
                .font(DS.font(.base, .medium)).foregroundStyle(Theme.textSecondary).lineLimit(1).fixedSize()
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .away = peek {
            Text("while you were away")
                .font(DS.font(.base, .medium)).foregroundStyle(Theme.textSecondary).lineLimit(1).fixedSize()
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .mode = peek {
            Text("asks nothing")
                .font(DS.font(.base, .medium)).foregroundStyle(Theme.textSecondary).lineLimit(1).fixedSize()
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .model(let change) = peek {
            Text(ModelLabel.peekText(from: change.from, to: change.to))
                .font(DS.font(.base, .medium)).foregroundStyle(Theme.textSecondary).lineLimit(1).fixedSize()
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .key(let alert) = peek {
            Text(KeyNotice.peekWords(alert.source))
                .font(DS.font(.base, .medium)).foregroundStyle(Theme.textSecondary).lineLimit(1).fixedSize()
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .clash = peek {
            Text("same file")
                .font(DS.font(.base, .medium)).foregroundStyle(Theme.textSecondary).lineLimit(1).fixedSize()
                .help(Self.describe(peek).help)
        } else if let peek = model.peek, case .answered = peek {
            Text("Answered")
                .font(DS.font(.base, .medium).monospacedDigit()).foregroundStyle(Theme.textSecondary).lineLimit(1)
        } else if let peek = model.peek, case .plugin(_, let news) = peek {
            Text(news.title)
                .font(DS.font(.base, .medium)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                .frame(maxWidth: 220, alignment: .leading)
        } else if let note = model.attentionNote {
            // Takes the right side over the artwork until it's dealt with.
            let bubble = AttentionBubble(kind: note.kind, size: note.icon == nil ? 13 : 9)
            Group {
                if let icon = note.icon {
                    Image(nsImage: icon).resizable().frame(width: 18, height: 18)
                        .overlay(alignment: .bottomTrailing) {
                            bubble.background(RoundedRectangle(cornerRadius: DS.Radius.xs, style: .continuous).fill(Theme.surface)).offset(x: 5, y: 4)
                        }
                        // Counts the bubble reaching past the corner.
                        .padding(.trailing, 5)
                } else {
                    bubble
                }
            }
            .help(note.help)
        } else if model.isPlaying {
            if model.hasActivity || model.peek != nil {
                // The agent has the left side: the bars sit on the artwork's
                // corner, like the "?" on the app icon, so the right stays small.
                Artwork(image: model.artwork, size: 20, corner: DS.Radius.sm)
                    .overlay(alignment: .bottomTrailing) {
                        EqualizerBars.mini(color: model.artworkTint ?? Self.barsColor, active: model.nowPlaying?.surelyPlaying ?? false)
                            .padding(2.5)
                            .background(RoundedRectangle(cornerRadius: DS.Radius.xs, style: .continuous).fill(Theme.surface))
                            .offset(x: 5, y: 4)
                    }
                    // Counts the bars reaching past the corner; their black
                    // backing doesn't show on the notch.
                    .padding(.trailing, 2.5)
            } else {
                EqualizerBars(color: Self.idleBarsColor)
            }
        } else if !model.quotas.isEmpty || !model.pluginBadges.isEmpty {
            HStack(spacing: 6) {
                // Plugins' badges first, nearest the notch: they're news; the quotas are standing numbers.
                ForEach(Array(model.pluginBadges.enumerated()), id: \.offset) { _, badge in
                    PluginBadgeView(badge: badge)
                }
                ForEach(model.quotas) { quota in
                    // Mark on top, percent below, so each agent is one narrow column.
                    VStack(spacing: 1.5) {
                        // Always the agent's own colour, so each is recognisable;
                        // the percent below carries the warning colour.
                        AgentMark(agent: quota.agent, size: 10)
                            // An open incident on this tool: a small dot on its mark.
                            .overlay(alignment: .topTrailing) {
                                if let incident = model.incidents[quota.agent] {
                                    Circle().fill(IncidentLine.color(incident)).frame(width: 5, height: 5)
                                        .background(Circle().fill(Theme.surface).padding(-1.5)).offset(x: 3, y: -2)
                                }
                            }
                        // The time left when it runs out within the hour.
                        Text(quota.text)
                            .font(DS.font(.xs, .semibold).monospacedDigit())
                            .lineLimit(1)
                            .fixedSize()
                            .foregroundStyle(quota.level == .critical ? Theme.critical
                                : quota.level == .warning ? Theme.warning
                                : Theme.textSecondary)
                    }
                    .help(quota.runsOutSoon ? quota.label + ", runs out in " + quota.text + " at this pace" : quota.label)
                }
            }
        }
    }
}

/// Amber "!" bubble: approve something. Blue "?" bubble: answer something.
struct AttentionBubble: View {
    let kind: Attention
    let size: CGFloat

    private static let question = NSColor(Theme.question)
    private static let approval = NSColor(Theme.warning)
    private static let light = NSColor(Theme.textPrimary)
    private static let dark = NSColor(Theme.surface)

    var body: some View {
        PulsingSymbol(name: kind == .question ? "questionmark.bubble.fill" : "exclamationmark.bubble.fill",
                      color: kind == .question ? Self.question : Self.approval,
                      glyph: kind == .question ? Self.light : Self.dark,
                      size: size)
            .id(kind)
    }
}

/// The closed notch's agent marks: one per agent with its count, at most two,
/// then "+N". An agent waiting for you shows as an amber bubble and always
/// gets one of the two slots (the board lists waiting agents first).
struct AgentBadge: View {
    let board: AgentBoard
    /// Agents whose approval cards are open.
    let approvals: Set<String>

    var body: some View {
        let marks = NotchMarks.make(board, approvalsFrom: approvals)
        return HStack(spacing: 6) {
            ForEach(marks.shown, id: \.agent) { entry in
                HStack(spacing: 2) {
                    // A waiting agent's mark holds still; its "!" or "?" shows on the right side.
                    PulsingSymbol(name: "", logo: entry.agent, color: AgentStyle.mark(entry.agent),
                                  size: 12, active: !entry.waiting)
                        .id("\(entry.agent)\(String(describing: entry.attention))")
                        .overlay(alignment: .bottomTrailing) {
                            if let badge = entry.helperProgress.badge {
                                HelperBadge(text: badge).offset(x: HelperBadge.reach, y: 4)
                            }
                        }
                        // Counts the badge reaching past the corner.
                        .padding(.trailing, entry.helperProgress.badge != nil ? HelperBadge.reach : 0)
                    if entry.count > 1 {
                        Text("\(entry.count)").font(DS.font(.sm, .bold).monospacedDigit()).foregroundStyle(Theme.textSecondary)
                    }
                }
                .help(entry.attention == .question ? "\(entry.agent) asks you something"
                      : entry.waiting ? "\(entry.agent) needs your approval"
                      : HelperProgress.slotHelp(marks: NotchMarks(shown: [entry], more: []), progress: entry.helperProgress))
            }
            if !marks.more.isEmpty {
                Text("+\(marks.more.count)")
                    .font(DS.font(.xs, .bold)).foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, 4).padding(.vertical, 1)
                    .background(Capsule().fill(DS.Fill.medium))
                    .help(marks.more.joined(separator: ", "))
            }
        }
    }
}

/// The count of running helpers on an agent's mark in the closed notch. Neutral,
/// like the "+N" chip: blue means a question waiting for you.
struct HelperBadge: View {
    let text: String
    /// How far it reaches past the mark's corner; the side pads by this much.
    static let reach: CGFloat = 5

    var body: some View {
        Text(text)
            .font(DS.font(.xs, .bold).monospacedDigit())
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 2.5)
            .background(Capsule().fill(DS.Fill.medium))
            .background(Capsule().fill(Theme.surface).padding(-1.5))
            .fixedSize()
    }
}

// MARK: Expanded

struct ExpandedView: View {
    @Bindable var model: AppModel
    let layout: NotchLayout

    /// The office runs to the panel's edges; everything else sits inside the inset.
    private var fullBleed: Bool {
        // Only the office itself; anything shown in its place (a summary, the hello) keeps the inset.
        model.showsOffice && model.approvals.isEmpty && model.limitBack == nil && !model.compactMusic
            && model.summary == nil && !model.welcome
    }

    var body: some View {
        VStack(spacing: 0) {
            header.frame(height: layout.notch.height)
            Group {
                if let approval = model.approvals.first {
                    ApprovalView(model: model, request: approval)
                } else if model.welcome {
                    // A new view per arrival, so a replayed intro runs its entrance again.
                    WelcomeView(model: model, room: layout.welcomeRoom)
                        .id(model.intro.arrival)
                } else if let summary = model.summary {
                    TurnSummaryView(model: model, turn: summary)
                } else if let back = model.limitBack {
                    LimitBackView(back: back)
                } else {
                    switch model.tab {
                    case .agents:
                        if model.showsOffice {
                            OfficeView(model: model)
                        } else {
                            AgentsView(model: model, digest: layout.agentsDigest(model))
                        }
                    case .usage:
                        if model.showAccounts { AccountsView(model: model) }
                        else if model.showsTokens { TokensView(model: model) }
                        else {
                            VStack(spacing: UsageBar.gap) {
                                UsageBar(model: model)
                                UsageView(model: model)
                            }
                        }
                    case .music: if model.compactMusic { CompactMusicView(model: model) } else { MusicView(model: model) }
                    case .bar: BarView(model: model)
                    case .clipboard: ClipboardView(model: model)
                    case .plugins: PluginsView(model: model)
                    }
                }
            }
            // The same room on every tab: the sides and bottom match the header's tabs.
            // The office runs edge to edge; its own bar keeps the inset.
            .padding(.horizontal, fullBleed ? 0 : NotchLayout.inset)
            .padding(.top, NotchLayout.contentTop)
            .padding(.bottom, fullBleed ? 0 : NotchLayout.inset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// The same header on every panel: three slots each side of the camera, packed
    /// from the outer edges, so the panel stays centred and both sides end the same
    /// distance from the camera. Left: Agents, Usage, Music. Right: Clipboard,
    /// Plugins and the agents' badge, which keeps its slot even when nothing runs.
    private var header: some View {
        let size = NotchEars.musicTab
        return HStack(spacing: 0) {
            tabs([Tab.agents, .usage, .music][...], size: size)
            Spacer(minLength: layout.notch.width)
            HStack(spacing: size.spacing) {
                tabs([Tab.clipboard, .plugins][...], size: size)
                AgentSlot(board: model.board, approvals: Set(model.approvals.map { AgentBoard.agentName($0.provider) }))
                    .frame(width: size.width, height: 22)
            }
        }
        .padding(.horizontal, NotchLayout.inset)
    }

    private func tabs(_ list: ArraySlice<Tab>, size: (width: Double, spacing: Double)) -> some View {
        HStack(spacing: size.spacing) {
            ForEach(Array(list), id: \.self) { tab in
                TabButton(tab: tab, selected: model.tab == tab && !model.showsCard, width: size.width,
                          help: tab == .agents ? (model.agentsOffice ? "Agents: the office. Click again for the list"
                                                                     : "Agents: the list. Click again for the office") : nil) {
                    // A tab clicked during the welcome or the short hello opens that tab.
                    if model.welcome {
                        model.endIntro("tab")
                        model.tab = tab
                        return
                    }
                    // Agents again, while on it: switch between the list and the office.
                    if tab == .agents && model.tab == .agents && !model.showsCard {
                        model.agentsOffice.toggle()
                        return
                    }
                    if model.tab != tab { model.showAccounts = false }
                    model.tab = tab
                    if tab == .usage { model.refreshPlan?() }
                    if tab == .music { model.refreshVolume?() }
                }
            }
        }
    }
}

/// The agents' badge in its header slot, one tab wide: the mark of the agent
/// that needs you (or has the most sessions) and how many are running.
struct AgentSlot: View {
    let board: AgentBoard
    let approvals: Set<String>

    var body: some View {
        let marks = NotchMarks.make(board, approvalsFrom: approvals)
        let total = board.working + board.waiting
        if let first = marks.shown.first {
            PulsingSymbol(name: "", logo: first.agent, color: AgentStyle.mark(first.agent), size: 12, active: !first.waiting)
                .id("\(first.agent)\(String(describing: first.attention))")
                .overlay(alignment: .bottomTrailing) {
                    if total > 1 {
                        // A tab-wide slot fits one digit and a plus; the exact counts are in the help.
                        Text(total > 9 ? "9+" : "\(total)").font(DS.font(.xs, .bold).monospacedDigit()).foregroundStyle(Theme.textSecondary)
                            .offset(x: 6, y: 3)
                    }
                }
                .help(HelperProgress.slotHelp(marks: marks, progress: marks.shown.first { $0.agent == HelperProgress.agent }?.helperProgress ?? HelperProgress()))
        }
    }
}

struct TabButton: View {
    let tab: Tab
    let selected: Bool
    var width: CGFloat = 30
    var help: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: tab.symbol)
                .font(DS.font(tab.iconStep, .semibold))
                .foregroundStyle(selected ? Theme.textPrimary : Theme.textMuted)
                .frame(width: width, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
                        .fill(selected ? DS.Fill.medium : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help ?? tab.rawValue.capitalized)
    }
}
