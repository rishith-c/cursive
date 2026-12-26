import CoreGraphics
import Foundation

/// The sun-path panel's picture (A17 option 2, prototypes/gems/sunpath.js): each column is one moment, its zenith
/// colour at the top running into its horizon colour below, from the sun's real height, greyed by the forecast cloud.
/// Baked once per day, forecast and size; pure, no UI.
enum SunPanel {
    /// One column's moment: the sun's height in degrees and how much of the sky is covered, 0…1.
    struct Moment: Equatable, Sendable { var elevation: Double; var cover: Double }

    /// The cover at a minute of the day, spread over about two hours each side (a Gaussian over the hourly values), so
    /// cloud comes and goes like weather instead of standing as upright bars. For the picture only: words and windows
    /// keep the hourly numbers.
    static func spread(_ hourly: [(minute: Double, cover: Double)], at m: Double) -> Double {
        var sum = 0.0, weights = 0.0
        for h in hourly { let d = (h.minute - m) / 60, w = exp(-d * d / 2); sum += w * h.cover; weights += w }
        return weights > 0 ? sum / weights : 0
    }

    /// Sun heights the two palettes are given at, in degrees.
    static let keys: [Double] = [-18, -12, -6, 0, 6, 12, 20, 32]
    private static let zenith = Spline("081932 152F4D 244A6C 34638A 3C79A3 347EAE 206EA3 145C99")
    private static let horizon = Spline("1B3251 555C75 D38779 FF914C FFD689 FFF0CF DBEDF5 B7E3F6")

    /// Cubic Hermite through the palette in OKLab; each knot's slope is that of its two neighbours.
    private struct Spline: Sendable {
        let points: [SIMD3<Double>], slopes: [SIMD3<Double>]
        init(_ hexes: String) {
            let p = hexes.split(separator: " ").map { h -> SIMD3<Double> in
                let v = Int(h, radix: 16)!
                return OKLab.from([Double(v >> 16) / 255, Double(v >> 8 & 255) / 255, Double(v & 255) / 255])
            }
            points = p
            slopes = p.indices.map { i in
                let a = max(0, i - 1), b = min(i + 1, p.count - 1)
                return (p[b] - p[a]) / (keys[b] - keys[a])
            }
        }
        func callAsFunction(_ e: Double) -> SIMD3<Double> {
            guard e > keys[0] else { return points[0] }
            guard let j = keys.firstIndex(where: { $0 >= e }) else { return points[points.count - 1] }
            let i = j - 1, h = keys[j] - keys[i], u = (e - keys[i]) / h
            let bend = slopes[i] * (1 - u) - slopes[j] * u
            return points[i] + (points[j] - points[i]) * smooth(u) + bend * (h * u * (1 - u))
        }
        /// Averaged over nearby sun heights, which softens the blue on either side of twilight.
        func soft(_ e: Double, step: Double) -> SIMD3<Double> {
            (self(e - 2 * step) + 4 * self(e - step) + 6 * self(e) + 4 * self(e + step) + self(e + 2 * step)) / 16
        }
    }

    private struct Column {
        var top, bottom, cloud: SIMD3<Double>, veil: Double
        init(_ m: Moment) {
            top = zenith.soft(m.elevation, step: 5); bottom = horizon.soft(m.elevation, step: 2)
            cloud = [0.39 + 0.44 * smooth((m.elevation + 15) / 24), -0.012, -0.021]; veil = 0.84 * m.cover
        }
        func colour(_ v: Double) -> SIMD3<Double> {
            let sky = top + (bottom - top) * smooth((v - 0.12) / 0.89)
            return OKLab.to(sky + (cloud - sky) * veil)
        }
    }

    /// The colour at a moment, `v` of the way down the panel (0 top, 1 bottom), in sRGB 0…1.
    static func colour(_ m: Moment, at v: Double) -> SIMD3<Double> { Column(m).colour(v) }

    /// The picture, one column a moment. A fixed dither of ±1.4 levels keeps it free of bands.
    static func image(_ moments: [Moment], height: Int) -> CGImage? {
        let w = moments.count
        guard w > 0, height > 1 else { return nil }
        var bytes = [UInt8](repeating: 255, count: w * height * 4)
        var seed: UInt32 = 779
        func random() -> Double { seed = seed &* 1_664_525 &+ 1_013_904_223; return Double(seed) / 4_294_967_296 }
        for (x, m) in moments.enumerated() {
            let column = Column(m)
            for y in 0..<height {
                let c = column.colour(Double(y) / Double(height - 1)) * 255 + (random() - random()) * 1.4, k = (y * w + x) * 4
                for j in 0..<3 { bytes[k + j] = UInt8(max(0, min(255, c[j].rounded()))) }
            }
        }
        guard let data = CGDataProvider(data: Data(bytes) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: w, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    private static func smooth(_ t: Double) -> Double { let u = min(1, max(0, t)); return u * u * (3 - 2 * u) }
}
