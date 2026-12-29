import SwiftUI

/// Cloud the land stands out of, which is also the paper the words are on: white, soft at its top edge, drifting
/// slowly. One picture is made once from noise that repeats from side to side; three copies move past each other.
struct CloudSea: View {
    /// How far up the cloud reaches: 0 is under the bottom edge, 1 over the top.
    var level: Double
    /// Seconds it has drifted, where something else keeps the time (the demo, which can be paused).
    var drift: Double?
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Group {
            if let drift { sea(drift) }
            else { TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { sea(still ? 0 : $0.date.timeIntervalSinceReferenceDate) } }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    private func sea(_ time: Double) -> some View {
        Canvas { c, size in
            guard let edge = Self.edge else { return }
            let picture = c.resolve(Image(uiImage: edge)), top = size.height * (1.0 - level * 1.35)
            for (i, layer) in [(speed: 5.0, lift: 0.0, scale: 1.5), (speed: -8, lift: 0.09, scale: 1.15), (speed: 13, lift: 0.17, scale: 1.8)].enumerated() {
                let w = (size.height * layer.scale).rounded(), h = size.height * 0.42, y = top + size.height * layer.lift
                var x = (time * layer.speed + Double(i) * 311).truncatingRemainder(dividingBy: w); if x > 0 { x -= w }
                // Whole points, one over the next: no seam between two copies.
                x = x.rounded(.down)
                while x < size.width { c.draw(picture, in: CGRect(x: x, y: y, width: w, height: h)); x += w }
                c.fill(Path(CGRect(x: 0, y: y + h - 1, width: size.width, height: max(0, size.height - y - h) + 1)), with: .color(Kit.paper))
            }
        }
    }

    /// The cloud's upper edge: clear at the top, paper at the foot, with billows between, a little cooler in their hollows.
    private static let edge: UIImage? = {
        let w = 768, h = 320
        func hash(_ x: Int, _ y: Int) -> Double { var n = UInt64(bitPattern: Int64(x &* 374_761_393 &+ y &* 668_265_263)); n = (n ^ (n >> 13)) &* 1_274_126_177; return Double((n ^ (n >> 16)) & 0xffff) / 65_535 }
        func noise(_ x: Double, _ y: Double, _ period: Int) -> Double {
            let i = Int(floor(x)), j = Int(floor(y)), f = x - floor(x), g = y - floor(y), u = f * f * (3 - 2 * f), v = g * g * (3 - 2 * g)
            let a = hash(i % period, j), b = hash((i + 1) % period, j), c = hash(i % period, j + 1), d = hash((i + 1) % period, j + 1)
            return (a + (b - a) * u) * (1 - v) + (c + (d - c) * u) * v
        }
        func billow(_ x: Double, _ y: Double) -> Double {
            var sum = 0.0, size = 0.5, period = 6
            for _ in 0..<6 { sum += size * noise(x * Double(period), y * Double(period) * 1.1 + Double(period) * 3, period); size *= 0.52; period *= 2 }
            return sum
        }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        for y in 0..<h { for x in 0..<w {
            let u = Double(x) / Double(w), v = Double(y) / Double(h), n = billow(u, v * Double(h) / Double(w)), under = billow(u, (v + 0.05) * Double(h) / Double(w))
            let t = min(max((v * 1.75 - 0.55 + (n - 0.5) * 1.7) / 0.62, 0), 1), a = max(t * t * (3 - 2 * t), v > 0.86 ? (v - 0.86) / 0.14 : 0)
            let shade = min(max((n - under) * 1.6, 0), 0.16) * (1 - v), o = (y * w + x) * 4
            for (k, p) in [(255.0, 0.95), (254, 0.62), (250, 0.30)].enumerated() { bytes[o + k] = UInt8(max(0, p.0 * (1 - shade * p.1)) * a) }
            bytes[o + 3] = UInt8(a * 255)
        } }
        guard let data = CGDataProvider(data: Data(bytes) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB),
              let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        return UIImage(cgImage: cg)
    }()
}
