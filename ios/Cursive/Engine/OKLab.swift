import Foundation
import simd

/// Björn Ottosson's OKLab: a perceptual colour space, so mixing and lightening keep hue and chroma.
/// sRGB in 0…1 (gamma-encoded) in and out.
enum OKLab {
    static func from(_ c: SIMD3<Double>) -> SIMD3<Double> {
        func lin(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let r = lin(c.x), g = lin(c.y), b = lin(c.z)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return [0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s]
    }

    static func to(_ c: SIMD3<Double>) -> SIMD3<Double> {
        func enc(_ v: Double) -> Double { let v = min(1, max(0, v)); return v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055 }
        let v = linear(c)
        return [enc(v.x), enc(v.y), enc(v.z)]
    }

    /// Whether sRGB can show the colour.
    static func fits(_ c: SIMD3<Double>) -> Bool { let v = linear(c); return v.min() >= 0 && v.max() <= 1 }

    /// To linear sRGB, not clipped.
    private static func linear(_ c: SIMD3<Double>) -> SIMD3<Double> {
        let l = pow(c.x + 0.3963377774 * c.y + 0.2158037573 * c.z, 3)
        let m = pow(c.x - 0.1055613458 * c.y - 0.0638541728 * c.z, 3)
        let s = pow(c.x - 0.0894841775 * c.y - 1.2914855480 * c.z, 3)
        return [4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                -0.0041960863 * l - 0.7034186147 * m + 1.7076768910 * s]
    }

    /// a to b by t, in OKLab.
    static func mix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { to(from(a) + (from(b) - from(a)) * t) }
    static func distance(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { simd_distance(from(a), from(b)) }
}
