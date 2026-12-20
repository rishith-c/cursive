import MetalKit
import SwiftUI

/// What an orb is made of. Each mode picks one.
enum Material: Sendable {
    case cloud(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)   // deep, dark, middle, light
    case moon(light: Color, accent: Color, shadow: Color)
    case glow(light: Color, accent: Color, shadow: Color)

    static let leaf = Material.cloud([0.006, 0.072, 0.064], [0.024, 0.205, 0.142], [0.096, 0.648, 0.368], [0.83, 1, 0.84])
    static let water = Material.cloud([0.004, 0.018, 0.108], [0.026, 0.142, 0.385], [0.065, 0.55, 0.90], [0.73, 0.96, 1])
}

/// The orb at one moment. The caller owns the clock.
struct OrbFace: View {
    var material: Material, phase: Double, mesh = false
    var body: some View {
        GeometryReader { g in
            let s = g.size, r = s.width / 2
            switch material {
            case let .cloud(a, b, c, d):
                // Everything in the shader repeats every turn, so the phase stays small and exact.
                let p = phase.truncatingRemainder(dividingBy: 2 * .pi)
                Cloud(input: .init(a: .init(a, 0), b: .init(b, 0), c: .init(c, 0), d: .init(d, 0), phase: Float(p))).clipShape(Circle())
                    .overlay { if mesh { Image(decorative: dots, scale: 1).resizable().rotationEffect(.radians(0.07 * sin(phase))).clipShape(Circle()) } }
            case let .moon(light, accent, shadow):
                Circle().fill(RadialGradient(colors: [light, accent], center: UnitPoint(x: 0.37, y: 0.27), startRadius: r * 0.12, endRadius: r))
                    .overlay { Ellipse().fill(shadow).frame(width: r * 1.72, height: r * 2.4).offset(x: -r).frame(width: 2 * r, height: 2 * r).clipShape(Circle()) }
            case let .glow(light, accent, shadow):
                Circle().fill(RadialGradient(stops: [.init(color: light, location: 0), .init(color: accent, location: 0.52), .init(color: shadow, location: 1)],
                                             center: UnitPoint(x: 0.5 + 0.275 * sin(phase), y: 0.305), startRadius: 0, endRadius: r * 1.2))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The cloudy light, drawn by Orb.txt on every change of phase.
private struct Cloud: UIViewRepresentable {
    struct Input { var a, b, c, d: SIMD4<Float>, size = SIMD2<Float>.zero, phase: Float }
    var input: Input
    func makeUIView(context: Context) -> Face {
        let v = Face(frame: .zero, device: Shader.device)
        v.colorPixelFormat = .bgra8Unorm
        v.isPaused = true; v.enableSetNeedsDisplay = true; v.autoResizeDrawable = false
        v.isUserInteractionEnabled = false
        return v
    }
    func updateUIView(_ v: Face, context: Context) { v.input = input; v.setNeedsDisplay() }

    final class Face: MTKView {
        var input: Input?
        override func layoutSubviews() {
            super.layoutSubviews()
            // Steps of 64 pixels: an orb that breathes must not need a new buffer on every frame.
            let side = max(64, (bounds.width * traitCollection.displayScale / 64).rounded(.up) * 64)
            if drawableSize.width != side { drawableSize = CGSize(width: side, height: side); setNeedsDisplay() }
        }
        override func draw(_ rect: CGRect) {
            guard var input else { return }
            input.size = SIMD2(repeating: Float(drawableSize.width))
            Shader.draw(Shader.pipeline("orb", in: "Orb"), input, in: self)
        }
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
        TimelineView(.animation(paused: paused || still || !shown || phase != .active)) { content($0.date) }
            .onAppear { shown = true }.onDisappear { shown = false }
    }
}

/// Radians per second for the light in the orb and the wind in the ribbons.
func drift(_ now: Date, _ speed: Double = 0.51) -> Double { now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 86_400) * speed }

/// The full stop of a headline: the same orb, small.
struct Stop: View {
    @Environment(\.k) var k
    var size: CGFloat
    var body: some View {
        Clock { OrbFace(material: .leaf, phase: drift($0)) }.frame(width: size * 0.157 * k, height: size * 0.157 * k)
    }
}

/// A folded field of fine dots, drawn once. Its slopes press the dots into bright creases.
private let dots: CGImage = {
    let c = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x: 512, y: 512); c.scaleBy(x: 512, y: -512)
    for j in -42...42 {
        for i in -39...39 {
            let u = Double(i) / 32, v = Double(j) / 34, r = hypot(u, v)
            if r > 1.12 { continue }
            let a = atan2(v, u)
            let fold = 0.084 * sin(5 * a + 0.33) + 0.033 * sin(9 * a - 0.28) + 0.041 * cos(3 * a)
            let k = 0.99 - 0.126 * r * r + fold * r, ridge = exp(-pow((r - 0.94) / 0.13, 2))
            let x = u * k + 0.05 * sin(6 * v + 1.5 * u) + 0.026 * cos(9 * u - 3 * v)
            let y = v * k + 0.064 * cos(u * 5 + v * 2) + 0.04 * sin(7 * u - 1.6 * v) + ridge * (0.086 * sin(6 * u + v * 2.6) + 0.045 * cos(11 * u - v * 2))
            let alpha = min(1, max(0, (0.34 + 0.5 * ridge + 0.13 * cos(u * 6 + v * 2)) * min(1, (1.12 - r) * 7))), s = 0.0038 + 0.0011 * ridge
            c.setFillColor(red: 243 / 255, green: 1, blue: 253 / 255, alpha: alpha)
            c.fillEllipse(in: CGRect(x: x - s, y: y - s, width: 2 * s, height: 2 * s))
        }
    }
    return c.makeImage()!
}()
