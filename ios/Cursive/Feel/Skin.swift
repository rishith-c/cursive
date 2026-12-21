import Foundation

/// A terrain style: the model's colours, the sky and the dial change together (docs/feel.md). Sage is free; the rest are Pro.
enum Skin: String, CaseIterable, Identifiable {
    case sage, clay, snow, night, blueprint, navy
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
    var pro: Bool { self != .sage }

    /// The model's colour from low ground to the top, as RGB 0 to 1.
    var ramp: [(Float, SIMD3<Float>)] {
        switch self {
        case .sage: [(0, [0.56, 0.64, 0.50]), (0.35, [0.68, 0.71, 0.56]), (0.62, [0.85, 0.78, 0.63]), (1, [0.94, 0.92, 0.87])]
        case .clay: [(0, [0.63, 0.45, 0.36]), (0.4, [0.76, 0.56, 0.43]), (0.7, [0.86, 0.70, 0.57]), (1, [0.95, 0.88, 0.80])]
        case .snow: [(0, [0.78, 0.80, 0.82]), (0.45, [0.88, 0.89, 0.91]), (1, [0.99, 0.99, 1.0])]
        case .night: [(0, [0.10, 0.13, 0.18]), (0.5, [0.18, 0.22, 0.30]), (1, [0.36, 0.41, 0.52])]
        case .blueprint: [(0, [0.10, 0.25, 0.48]), (1, [0.16, 0.34, 0.62])]
        // The ticket's and the cards' set (docs/gems.md): blue-grey land, paler toward the tops, navy contours.
        case .navy: [(0, [0.33, 0.41, 0.52]), (0.45, [0.53, 0.60, 0.69]), (1, [0.80, 0.83, 0.88])]
        }
    }
    /// Contour lines: how dark they make the surface (negative lightens, for the dark skins).
    var contour: Float { switch self { case .night: -0.35; case .blueprint: -0.6; case .navy: 0.45; default: 0.07 } }
    /// The colour contour lines darken toward (black for the light skins, navy for navy).
    var lineInk: SIMD3<Float> { self == .navy ? [0.08, 0.17, 0.28] : [0, 0, 0] }
    /// Hillshade from the north-west, so ridges read at card size: 0 is off.
    var hillshade: Float { self == .navy ? 0.4 : 0 }
    /// The sky behind the model, top and bottom (RGB 0 to 1), when no hour is drawn.
    var skyTones: (SIMD3<Float>, SIMD3<Float>) {
        switch self {
        case .sage: ([0.80, 0.86, 0.90], [0.98, 0.97, 0.94])
        case .clay: ([0.93, 0.80, 0.70], [0.99, 0.95, 0.90])
        case .snow: ([0.84, 0.89, 0.94], [0.99, 0.99, 1.0])
        case .night: ([0.05, 0.07, 0.13], [0.16, 0.19, 0.28])
        case .blueprint: ([0.07, 0.19, 0.38], [0.12, 0.27, 0.50])
        case .navy: ([0.80, 0.84, 0.89], [0.96, 0.96, 0.97])
        }
    }
    /// Night and Blueprint keep their own sky at every hour; the others take the hour's sky.
    var ownSky: Bool { self == .night || self == .blueprint }
    /// The skin in use: Sage unless Pro chose another.
    static func current(pro: Bool) -> Skin {
        let s = Skin(rawValue: UserDefaults.standard.string(forKey: "skin") ?? "") ?? .sage
        return s.pro && !pro ? .sage : s
    }
}
