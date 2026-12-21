import SwiftUI

/// Type straight on a photo (the Sky screen's place, time and verdict): ink where the photo is light enough for ink,
/// white where it is dark enough for white, and where it is neither (a mid-tone sky) white over the least dimming of
/// the photo that brings white to the target. Grounds are linear luminance 0…1 of the rows behind the text.
enum OnPhoto {
    /// 4.5:1 with a margin, since a row's mean hides its brighter and darker parts.
    static let target = 5.0
    static let ink = Frost.luminance(SIMD3(0x20, 0x26, 0x20) / 255)

    struct Choice: Equatable { var white: Bool; var dim: Double }

    static func ratio(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }

    /// The ground after the hour's dimming of the photo (black at `dim` over it, composited in sRGB).
    static func dimmed(_ ground: Double, _ dim: Double) -> Double { linear(encode(ground) * (1 - dim)) }

    /// `maxDim` caps the dimming: 0.15 over a real photo (no wash over a photo), more over a drawn sky.
    static func pick(_ grounds: [Double], maxDim: Double = 0.6, target: Double = OnPhoto.target) -> Choice {
        guard let darkest = grounds.min(), let brightest = grounds.max() else { return Choice(white: false, dim: 0) }
        if ratio(darkest, ink) >= target { return Choice(white: false, dim: 0) }
        if ratio(brightest, 1) >= target { return Choice(white: true, dim: 0) }
        // White over the brightest row dimmed to the luminance white needs.
        let need = 1.05 / target - 0.05
        return Choice(white: true, dim: min(maxDim, max(0, 1 - encode(need) / encode(brightest))))
    }

    /// Whether the chosen colour (ink or white, no dimming) reaches `target` on every ground row.
    static func reaches(_ grounds: [Double], white: Bool, target: Double) -> Bool {
        !grounds.isEmpty && grounds.allSatisfy { ratio($0, white ? 1 : ink) >= target }
    }

    private static func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    private static func encode(_ l: Double) -> Double { l <= 0.0031308 ? l * 12.92 : 1.055 * pow(l, 1 / 2.4) - 0.055 }
}
