import SwiftUI

/// Ink straight on the sharp part of a photo or a drawn sky (the Sky screen's place, Discover's town): the least paper
/// over it that lets the ink read. Grounds are linear luminance, 0…1.
enum OnPhoto {
    /// 7:1 with a margin, since a ground measured from a small copy hides its darkest pixels (a bay full of houses and
    /// trees read at 6.5 with 7.5 here).
    static let target = 8.4
    static let ink = Frost.luminance(SIMD3(0x0B, 0x0C, 0x0E) / 255)

    static func ratio(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }

    /// How strong the paper is, 0…1: nothing where the photo is light enough already.
    static func veil(_ grounds: [Double]) -> Double {
        guard let darkest = grounds.min() else { return 0 }
        let need = target * (ink + 0.05) - 0.05, a = encode(darkest), b = encode(need)
        return a >= b ? 0 : min(1, (b - a) / (1 - a))
    }

    static func veiled(_ ground: Double, _ a: Double) -> Double { linear(encode(ground) * (1 - a) + a) }

    private static func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    private static func encode(_ l: Double) -> Double { l <= 0.0031308 ? l * 12.92 : 1.055 * pow(l, 1 / 2.4) - 0.055 }
}
