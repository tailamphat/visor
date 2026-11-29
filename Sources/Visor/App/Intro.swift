import AppKit
import SwiftUI
import VisorCore

/// The first-launch intro, "spotlight stage": the screen dims, Visor's icon rises
/// toward you in the middle, a glint flashes across it, it squashes and launches
/// up into the notch on a light trail, the notch catches it with a glow and
/// sparks, and opens to say hello. One click-through window just under the
/// notch's, all Core Animation, gone after about five seconds.
@MainActor
final class IntroController {
    private var window: NSWindow?
    /// Counts plays: a replay takes over, so only the latest play opens the
    /// notch and clears its own window.
    private var plays = 0
    /// About 30% slower than the first cut, so each beat lands.
    /// The beats were timed on a 4.6 s timeline; the flight up to the notch
    /// (0.42 to 0.54 of it) gets 2 s longer, everything else keeps its pace.
    private static let base: CFTimeInterval = 4.6
    private static let flight = (from: 0.42, to: 0.54, extra: 2.0)
    private let duration: CFTimeInterval = base + flight.extra

    /// The intro's light, from the palette (`DS.Palette.intro*`), made once.
    private typealias Glow = DesignComponents.IntroLight

    private enum Light {
        static let glow = NSColor(DS.Palette.introGlow)
        static let sky = NSColor(DS.Palette.introSky)
        static let spark = NSColor(DS.Palette.introSpark)
        static let violet = NSColor(DS.Palette.violet)
        static let warm = NSColor(Theme.claude)
        static let white = NSColor(Theme.textPrimary)
    }

    /// A moment on the 4.6 s timeline, in seconds on the real one.
    private static func seconds(_ fraction: Double) -> Double {
        let s = fraction * base, a = flight.from * base, b = flight.to * base
        if s <= a { return s }
        if s <= b { return a + (s - a) * (b - a + flight.extra) / (b - a) }
        return s + flight.extra
    }

    /// Key times written on the 4.6 s timeline, for an animation `length` long.
    private func times(_ fractions: [Double], length: Double? = nil) -> [NSNumber] {
        let total = length ?? duration
        return fractions.map { NSNumber(value: min(1, Self.seconds($0 * (length.map { ($0 - Self.flight.extra) / Self.base } ?? 1)) / total)) }
    }

    /// Plays on `screen`; `arrive` runs when the icon reaches the notch, to open it.
    func play(on screen: NSScreen, arrive: @escaping () -> Void) {
        // A replay while one plays: the old window goes now, not left behind.
        self.window?.orderOut(nil)
        plays += 1
        let play = plays
        let frame = screen.frame
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.level = .statusBar
        window.isOpaque = false
        window.backgroundColor = .clear
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let view = NSView(frame: NSRect(origin: .zero, size: frame.size))
        view.wantsLayer = true
        window.contentView = view
        window.orderFrontRegardless()
        self.window = window
        guard let root = view.layer else { return }

        let w = frame.width, h = frame.height
        let centre = CGPoint(x: w / 2, y: h * 0.55)
        let notch = CGPoint(x: w / 2, y: h - 16)
        let start = CACurrentMediaTime() + 0.05

        // The stage lights go down around the centre, and come back up at the end.
        let dim = CALayer()
        dim.frame = root.bounds
        dim.backgroundColor = NSColor(Theme.surface).withAlphaComponent(Glow.dim).cgColor
        dim.opacity = 0
        root.addSublayer(dim)
        animate(dim, "opacity", [0, 1, 1, 0.25, 0], times([0, 0.1, 0.7, 1, 1], length: duration + 0.6), start: start, length: duration + 0.6)

        // A soft halo behind the icon.
        let halo = CAGradientLayer()
        halo.type = .radial
        halo.bounds = CGRect(x: 0, y: 0, width: 220, height: 220)
        halo.position = centre
        halo.colors = [Light.glow.withAlphaComponent(Glow.halo).cgColor, Light.warm.withAlphaComponent(Glow.haloWarm).cgColor,
                       NSColor.clear.cgColor]
        halo.locations = [0, 0.45, 1]
        halo.startPoint = CGPoint(x: 0.5, y: 0.5)
        halo.endPoint = CGPoint(x: 1, y: 1)
        halo.opacity = 0
        root.addSublayer(halo)
        animate(halo, "opacity", [0, 1, 0.9, 0], times([0, 0.18, 0.4, 0.5]), start: start)
        animate(halo, "transform.scale", [0.3, 1.3, 1.1, 1.6], times([0, 0.18, 0.4, 0.5]), start: start)

        // The light trail from the icon to the notch.
        let trail = CAGradientLayer()
        trail.colors = [Light.sky.cgColor, Light.violet.withAlphaComponent(Glow.trailMiddle).cgColor,
                        Light.warm.withAlphaComponent(Glow.trailWarm).cgColor, NSColor.clear.cgColor]
        trail.locations = [0, 0.35, 0.7, 1]
        trail.startPoint = CGPoint(x: 0.5, y: 1)
        trail.endPoint = CGPoint(x: 0.5, y: 0)
        trail.anchorPoint = CGPoint(x: 0.5, y: 1)
        trail.bounds = CGRect(x: 0, y: 0, width: 8, height: notch.y - centre.y)
        trail.position = notch
        trail.cornerRadius = CGFloat(Glow.trailRadius)
        trail.opacity = 0
        root.addSublayer(trail)
        animate(trail, "opacity", [0, 0, 1, 0], times([0, 0.42, 0.5, 0.62]), start: start)
        animate(trail, "transform.scale.y", [0.01, 0.01, 1, 0.05], times([0, 0.42, 0.52, 0.62]), start: start)

        // The icon: rises toward you, settles, a little bob, squash, then launch.
        let icon = CALayer()
        icon.bounds = CGRect(x: 0, y: 0, width: 72, height: 72)
        icon.position = centre
        icon.contents = NSApp.applicationIconImage
        icon.contentsGravity = .resizeAspect
        icon.shadowColor = NSColor.black.cgColor
        icon.shadowOpacity = 0.5
        icon.shadowRadius = 14
        icon.shadowOffset = CGSize(width: 0, height: -10)
        icon.opacity = 0
        root.addSublayer(icon)
        let iconTimes = times([0, 0.18, 0.28, 0.36, 0.42, 0.54, 0.58])
        animate(icon, "position.y", [centre.y - 40, centre.y, centre.y, centre.y + 4, centre.y - 6, notch.y, notch.y], iconTimes, start: start)
        animate(icon, "transform.scale.x", [0.8, 1.1, 1, 1, 1.05, 0.3, 0.1], iconTimes, start: start)
        animate(icon, "transform.scale.y", [0.8, 1.1, 1, 1, 0.93, 0.5, 0.1], iconTimes, start: start)
        animate(icon, "opacity", [0, 1, 1, 1, 1, 1, 0], iconTimes, start: start)

        // A glint flashing across it.
        let glint = CAGradientLayer()
        glint.colors = [NSColor.clear.cgColor, Light.white.withAlphaComponent(Glow.glint).cgColor, NSColor.clear.cgColor]
        glint.startPoint = CGPoint(x: 0, y: 0.5)
        glint.endPoint = CGPoint(x: 1, y: 0.5)
        glint.bounds = CGRect(x: 0, y: 0, width: 240, height: 2)
        glint.position = centre
        glint.opacity = 0
        root.addSublayer(glint)
        animate(glint, "opacity", [0, 0, 1, 0], times([0, 0.18, 0.22, 0.3]), start: start)
        animate(glint, "transform.scale.x", [0.2, 0.2, 1, 1.4], times([0, 0.18, 0.22, 0.3]), start: start)

        // The notch catches it: a glow around the notch and a burst of sparks.
        let glow = CALayer()
        glow.bounds = CGRect(x: 0, y: 0, width: 220, height: 40)
        glow.position = CGPoint(x: notch.x, y: h - 14)
        glow.cornerRadius = CGFloat(Glow.glowRadius)
        glow.backgroundColor = Light.glow.withAlphaComponent(Glow.glow).cgColor
        glow.shadowColor = Light.glow.cgColor
        glow.shadowOpacity = 1
        glow.shadowRadius = 24
        glow.shadowOffset = .zero
        glow.opacity = 0
        root.addSublayer(glow)
        animate(glow, "opacity", [0, 0, 1, 0], times([0, 0.53, 0.57, 0.8]), start: start)
        for i in 0..<14 {
            let a = Double.pi + Double(i) / 13 * Double.pi
            let r = 60 + Double(i % 3) * 26
            let spark = CALayer()
            spark.bounds = CGRect(x: 0, y: 0, width: 4, height: 4)
            spark.cornerRadius = CGFloat(Glow.sparkRadius)
            spark.backgroundColor = Light.spark.cgColor
            spark.shadowColor = Light.sky.cgColor
            spark.shadowOpacity = 1
            spark.shadowRadius = 4
            spark.shadowOffset = .zero
            spark.position = CGPoint(x: notch.x, y: h - 26)
            spark.opacity = 0
            root.addSublayer(spark)
            let end = CGPoint(x: notch.x + cos(a) * r, y: h - 26 + sin(a) * r * 0.5 - 20)
            animate(spark, "opacity", [0, 0, 1, 0], times([0, 0.52, 0.55, 0.75]), start: start + Double(i % 4) * 0.03)
            animate(spark, "position", [NSValue(point: spark.position), NSValue(point: spark.position), NSValue(point: end)],
                    times([0, 0.52, 0.75]), start: start + Double(i % 4) * 0.03)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + Self.seconds(Self.flight.to)) { [weak self] in
            guard self?.plays == play else { return }
            arrive()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.8) { [weak self] in
            guard let self, self.plays == play else { return }
            self.window?.orderOut(nil)
            self.window = nil
        }
    }

    private func animate(_ layer: CALayer, _ keyPath: String, _ values: [Any], _ times: [NSNumber], start: CFTimeInterval,
                         length: CFTimeInterval? = nil) {
        let animation = CAKeyframeAnimation(keyPath: keyPath)
        animation.values = values
        animation.keyTimes = times
        animation.duration = length ?? duration
        animation.beginTime = start
        animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.2, 1)
        animation.fillMode = .both
        animation.isRemovedOnCompletion = false
        layer.add(animation, forKey: keyPath)
    }
}

/// What the notch says at launch: the first time, hello, the three pillars, the
/// trust line and a way in (mockup FT2 A); every time after, the short hello with
/// the version. Words from `Featured.welcome`.
struct WelcomeView: View {
    let model: AppModel
    /// The full welcome's content room (`NotchLayout.welcomeRoom`): its own height,
    /// less on a short panel, where the trust line and then the sub line give way.
    var room = CGFloat(Featured.Welcome.height)
    /// The short hello's content height.
    static let briefHeight = CGFloat(Featured.Welcome.briefHeight)

    var body: some View {
        let settled = model.welcomeSettled
        // What this arrival is, kept while it fades out (`welcomeBrief` is false by then).
        let brief = model.intro.arrived == .hello
        VStack(spacing: CGFloat(DesignComponents.Welcome.gap)) {
            // A focus pull: the letters start wide apart and blurred, then drift
            // together as the blur clears.
            HStack(spacing: settled ? -0.3 : 9) {
                ForEach(Array(Featured.welcome.title.enumerated()), id: \.offset) { _, letter in
                    Text(String(letter))
                }
            }
            .font(DS.font(.display, .light))
            .foregroundStyle(Theme.textPrimary)
            .blur(radius: settled ? 0 : 8)
            .opacity(settled ? 1 : 0)
            .animation(.timingCurve(0.2, 0.7, 0.2, 1, duration: 1.4), value: settled)
            if brief {
                Text(LocalBuild.helloLine)
                    .font(DS.font(.md)).foregroundStyle(Theme.textSecondary)
                    .overlay(alignment: .bottom) {
                        // Local builds only: a pen line draws once under the version.
                        if LocalBuild.look.helloPen {
                            PenLine().frame(height: DS.Space.xs).offset(y: DS.Space.xs).allowsHitTesting(false)
                        }
                    }
                    .opacity(settled ? 1 : 0)
                    .animation(.easeOut(duration: 0.6).delay(0.9), value: settled)
            } else {
                let copy = Featured.welcome
                let parts = Featured.Welcome.parts(room: Double(room))
                Group {
                    if parts.contains(.sub) {
                        Text(copy.sub).font(DS.font(.md)).foregroundStyle(Theme.textSecondary)
                    }
                    WelcomePillars(rows: copy.rows).padding(.top, DS.Space.xs)
                    // The Allow button's style and key: mint with dark text, Return presses it.
                    Button { model.dismissWelcome() } label: {
                        Label { KeyHint(title: copy.button, key: "↩") } icon: { Image(systemName: "checkmark") }
                    }
                    .buttonStyle(ConsentButton(kind: .allow))
                    .padding(.top, DS.Space.xs)
                    if parts.contains(.trust) {
                        Text(copy.trust).font(DS.font(.sm)).foregroundStyle(Theme.textMuted)
                    }
                }
                // The line and the button follow once the title has landed.
                .opacity(settled ? 1 : 0)
                .offset(y: settled ? 0 : 6)
                .animation(.easeOut(duration: 0.6).delay(1.3), value: settled)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The short hello closes on a click, as it would by itself.
        .contentShape(Rectangle())
        .onTapGesture {
            guard model.welcomeBrief else { return }
            model.endIntro("click")
            if !model.showsCard { model.expanded = false }
        }
        // Settles this arrival only: a replay gets a new view (NotchView keys it
        // by arrival), so its words fade in again instead of staying dim.
        .onAppear {
            let arrival = model.intro.arrival
            DispatchQueue.main.async {
                // Only a real change writes the model (an old view's late call doesn't).
                guard arrival == model.intro.arrival, !model.intro.isSettled else { return }
                model.intro.settle(arrival: arrival)
            }
        }
    }
}

/// The welcome's three pillars in one raised card: a mark in its tint (approval
/// amber, done green, accent blue, as the closed notch shows them), a title over one line.
private struct WelcomePillars: View {
    private typealias W = DesignComponents.Welcome
    let rows: [Featured.WelcomeRow]
    /// One per pillar, in `Featured.pillars` order.
    private static let tints = [Theme.warning, Theme.good, Theme.accent]

    var body: some View {
        VStack(alignment: .leading, spacing: CGFloat(W.rowGap)) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                // Keyed by the row's pillar, so a reordered row keeps its colour.
                let tint = Self.tints[row.pillar % Self.tints.count]
                HStack(spacing: CGFloat(W.markGap)) {
                    Image(systemName: row.symbol)
                        .font(DS.font(.sm, .bold))
                        .foregroundStyle(tint.onColour)
                        .frame(width: CGFloat(W.mark), height: CGFloat(W.mark))
                        .background(Circle().fill(tint.solidFill))
                    VStack(alignment: .leading, spacing: DS.Space.none) {
                        Text(row.title).font(DS.font(.md, .semibold)).foregroundStyle(Theme.textPrimary)
                        Text(row.line).font(DS.font(.base)).foregroundStyle(Theme.textSecondary)
                    }
                    .lineLimit(1)
                }
            }
        }
        .padding(CGFloat(W.cardInset))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous).fill(Theme.raised))
    }
}

/// A local build's hello: a pen line drawn once, left to right, under the
/// version line, blueprint fading into violet (mockup E1 "Blueprint").
struct PenLine: NSViewRepresentable {
    func makeNSView(context: Context) -> PenLineView { PenLineView() }
    func updateNSView(_ nsView: PenLineView, context: Context) {}
}

/// One gradient masked by a stroked line; the line's `strokeEnd` runs from 0
/// to 1 once (Core Animation, no repeat) and the finished line stays as the
/// layer's own value, so nothing is left animating.
final class PenLineView: NSView {
    private typealias B = DesignComponents.Blueprint
    private let gradient = CAGradientLayer()
    private let stroke = CAShapeLayer()
    private var drawn = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        gradient.colors = [NSColor(DS.Palette.blueprint).cgColor, NSColor(DS.Palette.violet).cgColor]
        gradient.startPoint = CGPoint(x: 0, y: 0.5)
        gradient.endPoint = CGPoint(x: 1, y: 0.5)
        stroke.lineWidth = CGFloat(B.penWidth)
        stroke.lineCap = .round
        // Only the mask's alpha counts.
        stroke.strokeColor = NSColor(Theme.textPrimary).cgColor
        stroke.fillColor = nil
        gradient.mask = stroke
        layer?.addSublayer(gradient)
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // Sublayers drawn at the screen's scale, so the line stays sharp on Retina.
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        gradient.contentsScale = scale
        stroke.contentsScale = scale
        gradient.frame = bounds
        stroke.frame = bounds
        // Inset by half the width so the round caps stay inside the gradient.
        let cap = CGFloat(B.penWidth) / 2
        let path = CGMutablePath()
        path.move(to: CGPoint(x: cap, y: bounds.midY))
        path.addLine(to: CGPoint(x: max(cap, bounds.maxX - cap), y: bounds.midY))
        stroke.path = path
        CATransaction.commit()
        guard !drawn, bounds.width > 0 else { return }
        drawn = true
        let draw = CABasicAnimation(keyPath: "strokeEnd")
        draw.fromValue = 0
        draw.toValue = 1
        draw.duration = B.penSeconds
        draw.beginTime = CACurrentMediaTime() + B.penDelay
        draw.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0.7, 0.2, 1)
        // Hidden until it starts; once done the animation goes and strokeEnd's own 1 shows.
        draw.fillMode = .backwards
        stroke.add(draw, forKey: "draw")
    }
}
