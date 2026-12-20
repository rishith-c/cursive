import MetalKit
import SwiftUI

/// The one glowing ball. It lives behind every screen and is never replaced: a screen only says where it rests, what
/// colour it gives off and what the page is. It is always whole and round, and answers with light and size.
@MainActor final class Ball: NSObject, MTKViewDelegate {
    static let shared = Ball()
    nonisolated static let green = SIMD3<Double>(0.012, 0.92, 0.44)
    static let sweep = Layout.it.motion.sweep

    /// Where the page opens from and how far it has to go, in points. The circle that cuts the words uses the same two.
    nonisolated(unsafe) private(set) static var origin = CGPoint.zero
    nonisolated(unsafe) private(set) static var reach: CGFloat = 1000

    var level: @MainActor () -> Double = { 0 }      // the voice, 0 to 1
    var thinking = false
    var held = false                    // a finger moves it
    var nudge: CGFloat = 0              // and how far, in points
    var still = false
    weak var view: MTKView?

    private var rest = CGRect.zero
    private var place = SIMD3<Double>.zero, speed = SIMD3<Double>.zero      // x, y, radius in points
    private var light = green, goal = green
    private var old = Color.black, page = Color.black
    private var opened = Date.distantPast, burst: Color?, last = CACurrentMediaTime()
    private var time = 2.4, voice = 0.0, thought = 0.0, flash = 0.0

    /// A new page opens out of the ball. Call it in the same turn as the change of screen. A burst of colour can lead it.
    func open(burst: Color? = nil) {
        if place != .zero { Self.origin = CGPoint(x: place.x, y: place.y) }
        old = page; opened = .now; self.burst = burst
        if burst != nil { flare() }
    }
    func rest(in box: CGRect) {
        guard box.width > 0 else { return }
        rest = box
        if place == .zero { Self.origin = CGPoint(x: box.midX, y: box.midY)
            place = [box.midX, box.midY, 0]         // the first time, it lights up from nothing
        }
        view?.setNeedsDisplay()
    }
    func glow(_ colour: SIMD3<Double>, on paper: Color) {
        if opened == .distantPast, !paper.isDark { open() }      // the app starts in the dark and opens into paper
        goal = colour; page = paper
        view?.setNeedsDisplay()
    }
    /// It understood.
    func flare() { flash = 1 }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        let now = CACurrentMediaTime(), dt = min(0.05, now - last)
        last = now
        let size = view.bounds.size, scale = Double(view.drawableSize.width / max(1, size.width))
        Self.reach = hypot(size.width, size.height)
        let target = SIMD3<Double>(rest.midX + nudge, rest.midY, rest.width / 2)
        if still { place = target; speed = .zero; light = goal; flash = 0; voice = 0 } else {
            // One acceleration and one brake, never past the mark. A new place bends the path at once.
            let w = held ? 45.0 : 9.5, h = dt / 4
            for _ in 0..<4 { speed += ((target - place) * w * w - speed * 2 * w) * h; place += speed * h }
            light += (goal - light) * (1 - exp(-dt / 0.2))
            voice += (level() - voice) * (1 - exp(-dt / 0.12))
            thought += ((thinking ? 1 : 0) - thought) * (1 - exp(-dt / 0.3))
            flash *= exp(-dt / 0.5)
            time += dt * (1 + 2.5 * thought)        // it turns faster inside while it thinks
        }
        guard place.z > 0.3 else { return }
        let seconds = still ? 10 : Date.now.timeIntervalSince(opened), far = Self.reach * scale + 20
        let front = Self.sweep.value(seconds) * far, inner = burst == nil ? front : Self.sweep.value(seconds - 0.2) * far
        let pixels = { (p: CGPoint) in SIMD2<Float>(Float(p.x * scale), Float(p.y * scale)) }
        Shader.draw(Shader.pipeline("ball", in: "Ball", vertex: "rays"), Input(
            colour: SIMD4<Float>(Float(light.x), Float(light.y), Float(light.z), 0), old: old.display, page: page.display, band: burst?.display ?? .zero,
            centre: pixels(CGPoint(x: place.x, y: place.y)), from: pixels(Self.origin), size: pixels(CGPoint(x: size.width, y: size.height)),
            radius: Float(max(0.5, place.z) * scale), front: Float(front), inner: Float(inner),
            time: Float(time.truncatingRemainder(dividingBy: 3600)), voice: Float(voice), thinking: Float(thought), understood: Float(flash)), vertices: 2160, in: view)
    }
    private struct Input { var colour, old, page, band: SIMD4<Float>, centre, from, size: SIMD2<Float>, radius, front, inner, time, voice, thinking, understood: Float }
}

extension Color {
    /// Display values for the shader.
    fileprivate var display: SIMD4<Float> { let c = resolve(in: EnvironmentValues()); return [c.red, c.green, c.blue, 1] }
    /// The same hue as light: linear and bright.
    var light: SIMD3<Double> {
        let c = resolve(in: EnvironmentValues()), v = SIMD3<Double>(Double(c.linearRed), Double(c.linearGreen), Double(c.linearBlue))
        return v * (0.92 / max(0.01, v.max()))
    }
    var isDark: Bool { let c = resolve(in: EnvironmentValues()); return 0.3 * c.red + 0.59 * c.green + 0.11 * c.blue < 0.5 }
}
extension SIMD3<Double> {
    var colour: Color { Color(.sRGBLinear, red: x, green: y, blue: z) }
}

/// The whole page: its colour, the ball and its light.
struct BallView: UIViewRepresentable {
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var scene
    var calm: Bool      // during a run the battery matters more
    func makeUIView(context: Context) -> MTKView {
        let v = MTKView(frame: .zero, device: Shader.device)
        v.colorPixelFormat = .bgra8Unorm
        v.contentScaleFactor = 2        // light has no finer detail
        v.delegate = Ball.shared
        v.isUserInteractionEnabled = false
        Ball.shared.view = v
        return v
    }
    func updateUIView(_ v: MTKView, context: Context) {
        Ball.shared.still = still
        v.preferredFramesPerSecond = calm ? 30 : 120
        v.enableSetNeedsDisplay = still
        v.isPaused = still || scene == .background
        if still { v.setNeedsDisplay() }
    }
}

/// Marks where the ball rests on a screen, and the colour of its light and of the page.
struct BallSpot: View {
    var light = Ball.green, page = Color.paper
    @State private var scheme: ColorScheme?
    var body: some View {
        Color.clear.allowsHitTesting(false).accessibilityHidden(true)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { Ball.shared.rest(in: $0) }
            .onChange(of: [light.colour, page], initial: true) { Ball.shared.glow(light, on: page) }
            .preferredColorScheme(scheme)
            .task(id: page) {       // the status bar changes when the sweep has passed it
                try? await Task.sleep(for: .seconds(0.4))
                if !Task.isCancelled { scheme = page.isDark ? .dark : .light }
            }
    }
}
/// The ball as the full stop of a headline.
struct Stop: View {
    @Environment(\.k) var k
    var size: CGFloat
    var body: some View { BallSpot().frame(width: size * 0.157 * k, height: size * 0.157 * k) }
}

extension View {
    /// The ball's light falls on the type near it. The ball is at x, y on the page, r wide.
    func lit(_ light: SIMD3<Double>, x: CGFloat, y: CGFloat, r: CGFloat, k: CGFloat) -> some View {
        overlay {
            RadialGradient(colors: [light.colour.opacity(0.75), light.colour.opacity(0.28), .clear], center: UnitPoint(x: x / Layout.page.width, y: y / Layout.page.height), startRadius: r * k, endRadius: r * 3 * k)
                .blendMode(.sourceAtop).allowsHitTesting(false)
        }
        .compositingGroup()
    }
}

/// Runs a clock while the view is on screen and the app is in front. Still under Reduce Motion.
struct Clock<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var phase
    @State private var shown = true
    var paused = false
    @ViewBuilder var content: (Date) -> Content
    var body: some View {
        TimelineView(.animation(paused: paused || still || !shown || phase != .active)) { t in ZStack(alignment: .topLeading) { content(t.date) } }
            .onAppear { shown = true }.onDisappear { shown = false }
    }
}

/// Radians per second for the wind in the ribbons.
func drift(_ now: Date, _ speed: Double = 0.51) -> Double { now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400) * speed }

// MARK: Type that arrives

/// One line whose letters rise and clear one after another: 3 frames apart, 27 frames each, as in prototypes/reel/take.js.
struct Letters: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var time = 0.0
    var text: String, size: CGFloat, delay = 0.14
    private var gap: Double { min(0.05, 0.6 / Double(max(1, text.count))) }
    private var length: Double { delay + gap * Double(text.count) + 0.45 }
    var body: some View {
        Text(text).hero(size).fixedSize().textRenderer(Arrive(time: still ? 100 : time, delay: delay, gap: gap))
            .onAppear { withAnimation(.linear(duration: length)) { time = length } completion: { time = 100 } }
    }
}
private struct Arrive: TextRenderer, Animatable {
    var time: Double, delay: Double, gap: Double
    var animatableData: Double { get { time } set { time = newValue } }
    var displayPadding: EdgeInsets { EdgeInsets(top: 30, leading: 30, bottom: 40, trailing: 30) }
    func draw(layout: Text.Layout, in c: inout GraphicsContext) {
        var i = 0
        for line in layout {
            for run in line {
                for glyph in run {
                    let u = (time - delay - gap * Double(i)) / 0.45
                    i += 1
                    if u >= 1 { c.draw(glyph); continue }
                    if u <= 0 { continue }
                    let p = Self.curve.value(at: u), box = glyph.typographicBounds.rect, foot = box.minY + box.height * 0.85
                    var g = c
                    g.translateBy(x: 0, y: (1 - p) * box.height * 0.3 + foot)
                    g.scaleBy(x: 1, y: max(0.02, sin(p * .pi / 2)))        // tips up from its foot
                    g.translateBy(x: 0, y: -foot)
                    g.addFilter(.blur(radius: (1 - p) * 5))
                    g.opacity = p
                    g.draw(glyph)
                }
            }
        }
    }
    private static let curve = UnitCurve.bezier(startControlPoint: .init(x: 0.2, y: 0.7), endControlPoint: .init(x: 0.28, y: 1))
}
