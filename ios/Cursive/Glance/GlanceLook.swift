import SwiftUI
import WidgetKit

// How a widget looks: its ground, its colours and its letters (docs: the widget design of 2026-12-29).

/// How iOS wants a widget drawn just now.
enum GlanceWay: Sendable {
    /// In its own colours.
    case colour
    /// Tinted by the person, or in clear glass: iOS takes the ground away and keeps only light and dark.
    case tinted
    /// On the Lock Screen.
    case lock
    /// Large beside the bed (StandBy), without a ground. iOS makes it red at night.
    case stand
}

extension EnvironmentValues {
    @Entry var glanceWay = GlanceWay.colour
    /// The ground that is worn, by its name.
    @Entry var glanceLook = "sky"
    /// Letters a little smaller than the design has them, where a long name would not fit (`GlanceFit`).
    @Entry var glanceScale: CGFloat = 1
}

extension Color {
    init(glance hex: UInt32, _ alpha: Double = 1) { self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, opacity: alpha) }
}

/// The colours of a face on its ground.
struct GlanceInk {
    /// Words and numbers; what is said beside them; what counts and what can be tapped; and a day without anything.
    var ink, soft, blue, idle: Color
    /// The six darknesses of a day in the log, the first for none.
    var steps: [Color]

    init(_ look: String, _ way: GlanceWay) {
        let light = Self(ink: Color(glance: 0x0B0C0E), soft: Color(glance: 0x545C66), blue: Color(glance: 0x0063D9), idle: Color(glance: 0xCDD6E1), steps: [0xE9EFF5, 0xCBE5FF, 0x8FC7FF, 0x4D9DF2, 0x0063D9, 0x003D85].map { Color(glance: $0) })
        func one(_ c: Color, soft: Double, idle: Double, steps: [Double]) -> Self { Self(ink: c, soft: c.opacity(soft), blue: c, idle: c.opacity(idle), steps: steps.map { c.opacity($0) }) }
        self = switch way {
        case .tinted: one(.white, soft: 0.94, idle: 0.32, steps: [0.14, 0.34, 0.5, 0.67, 0.84, 1])
        case .lock: one(.white, soft: 0.87, idle: 0.32, steps: [0.14, 0.34, 0.5, 0.67, 0.84, 1])
        case .stand: one(.white, soft: 0.87, idle: 0.32, steps: [0.14, 0.34, 0.5, 0.67, 0.84, 1])
        case .colour:
            !GlanceGround.has(look) ? light : GlanceGround.dark.contains(look) ? one(.white, soft: 0.94, idle: 0.4, steps: [0.14, 0.32, 0.48, 0.65, 0.82, 1])
                : one(Color(glance: 0x0B0C0E), soft: 1, idle: 0.31, steps: [0.09, 0.24, 0.4, 0.56, 0.74, 0.94])
        }
    }
    private init(ink: Color, soft: Color, blue: Color, idle: Color, steps: [Color]) { self.ink = ink; self.soft = soft; self.blue = blue; self.idle = idle; self.steps = steps }
}

/// The light behind a face: the one that is worn, drawn from the designer's own numbers.
struct GlanceGround: View {
    /// `paper`: a photo stands over it and goes into white. `beside`: the photo stands beside the words. `log`: the squares of
    /// the log need paper under them, below the count or beside it.
    enum Part: Sendable { case whole, paper, beside, logBelow, logBeside }
    var look = "sky", part = Part.whole
    @Environment(\.layoutDirection) private var direction

    /// The sky is what every look is that this version does not know.
    nonisolated static func has(_ look: String) -> Bool { known[look] != nil }
    /// The ones that carry white words.
    nonisolated static let dark: Set<String> = ["dusk", "aurora", "forest", "fire", "alpine", "graphite", "midnight", "tailwind", "stars"]

    var body: some View {
        Group {
            if let worn = Self.known[look] { made(worn) }
            else {
                switch part {
                case .whole: made(Self.sky)
                case .paper: Color.white
                case .beside: made(.init(180, [(0xE9F4FF, 0), (0xFFFFFF, 0.67)]))
                // The same sky, over sooner.
                case .logBelow: made(.init(172, [(0x419FFF, 0), (0x85C7FF, 0.13), (0xD9EEFF, 0.27), (0xFFFFFF, 0.38)]))
                case .logBeside: made(Self.sky).mask { LinearGradient(stops: [.init(color: .black, location: 0.02), .init(color: .clear, location: 0.42)], startPoint: .leading, endPoint: .trailing) }.background(.white)
                }
            }
        }
        // Its light comes from the side where reading ends.
        .environment(\.layoutDirection, .leftToRight).scaleEffect(x: direction == .rightToLeft ? -1 : 1)
        .accessibilityHidden(true)
    }

    /// A light as the design writes it: a line of colours at an angle, 180 being straight down, and over it perhaps a glow.
    struct Light: Sendable {
        var angle: Double, stops: [Gradient.Stop]
        var glow: Glow?
        init(_ angle: Double, _ stops: [(UInt32, Double)], _ glow: Glow? = nil) { self.angle = angle; self.stops = stops.map { .init(color: Color(glance: $0.0), location: $0.1) }; self.glow = glow }
        /// Its middle and how far it reaches, in parts of the widget. No reach: to the farthest corner. `round`: the same in all directions.
        struct Glow: Sendable { var x, y: Double, reach: CGSize? = nil, round = false, stops: [Gradient.Stop] }
    }
    private func made(_ light: Light) -> some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, a = light.angle * .pi / 180
            let half = (abs(w * sin(a)) + abs(h * cos(a))) / 2, x = sin(a) * half / max(1, w), y = -cos(a) * half / max(1, h)
            LinearGradient(stops: light.stops, startPoint: UnitPoint(x: 0.5 - x, y: 0.5 - y), endPoint: UnitPoint(x: 0.5 + x, y: 0.5 + y))
                .overlay {
                    if let glow = light.glow {
                        let r = Self.reach(glow, g.size)
                        EllipticalGradient(stops: glow.stops, center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                            .frame(width: r.width * 2, height: r.height * 2).position(x: glow.x * w, y: glow.y * h)
                    }
                }
                .clipped()
        }
    }
    private static func reach(_ glow: Light.Glow, _ size: CGSize) -> CGSize {
        if let r = glow.reach { return CGSize(width: r.width * size.width, height: r.height * size.height) }
        let x = max(glow.x, 1 - glow.x) * size.width, y = max(glow.y, 1 - glow.y) * size.height
        return glow.round ? CGSize(width: hypot(x, y), height: hypot(x, y)) : CGSize(width: x * 2.squareRoot(), height: y * 2.squareRoot())
    }
    nonisolated private static func stop(_ hex: UInt32, _ alpha: Double, _ at: Double) -> Gradient.Stop { .init(color: Color(glance: hex, alpha), location: at) }

    private static let sky = Light(172, [(0x419FFF, 0), (0x85C7FF, 0.25), (0xD9EEFF, 0.54), (0xFFFFFF, 0.78)])
    nonisolated private static let known: [String: Light] = [
        "pearl": .init(180, [(0xCBD7E6, 0), (0xFFFFFF, 0.53), (0xF8E8DB, 1)]),
        "midnight": .init(180, [(0x020711, 0), (0x091932, 1)], .init(x: 0.05, y: 1.08, reach: CGSize(width: 0.72, height: 0.44), stops: [stop(0x465F87, 1, 0), stop(0x465F87, 0, 1)])),
        "graphite": .init(127, [(0x0E1217, 0), (0x45484B, 0.42), (0x595D61, 0.51), (0x252729, 1)]),
        "snow": .init(180, [(0xE7F3FF, 0), (0xFFFFFF, 0.42), (0x84BAFB, 1)], .init(x: 0.91, y: 0.18, round: true, stops: [stop(0xFFFFFF, 1, 0), stop(0xFFFFFF, 0, 0.65)])),
        "meadow": .init(180, [(0x60B374, 0), (0x89C67B, 0.37), (0xFBFFE0, 0.9), (0xD8EDBA, 1)]),
        "clay": .init(151, [(0xFFB077, 0), (0xEE8960, 0.42), (0xDB6E4F, 1)], .init(x: 0.26, y: 0, stops: [stop(0xFFD6A5, 1, 0), stop(0xFFD6A5, 0, 0.52)])),
        "alpine": .init(180, [(0x002489, 0), (0x0059C6, 0.85), (0x2483DF, 0.95), (0xC2F1FF, 1)]),
        "clouds": .init(180, [(0x489EEC, 0), (0x74C5FB, 0.48), (0x89D7FF, 1)], .init(x: 0.74, y: 0.28, reach: CGSize(width: 1.2, height: 0.19), stops: [stop(0xF5FCFF, 0.7, 0), stop(0xF5FCFF, 0, 0.72)])),
        "tide": .init(180, [(0x3BACCF, 0), (0x8EDFE6, 0.34), (0xD7FFF7, 0.62), (0xEDCEA6, 1)]),
        "dawn": .init(180, [(0x62ADFF, 0), (0xACD3F2, 0.34), (0xFFF8E7, 0.57), (0xFF9F6B, 1)]),
        "dusk": .init(180, [(0x061E45, 0), (0x132D53, 0.4), (0x303A5D, 0.78), (0x8C6069, 0.93), (0xFFA772, 0.99), (0xFFD585, 1)]),
        "forest": .init(180, [(0x00442B, 0), (0x002016, 1)], .init(x: 0.94, y: 0, stops: [stop(0x417647, 1, 0), stop(0x417647, 0, 0.64)])),
        "lake": .init(180, [(0x9DB9D3, 0), (0xCBD3DF, 0.33), (0xFFEFEC, 0.53), (0x92ACC3, 1)]),
        "four": .init(127, [(0xE09772, 0), (0xF8F2EA, 0.54), (0x90B4D0, 1)]),
        "gold": .init(151, [(0xE1A75E, 0), (0xFFF3C9, 0.37), (0xCE852D, 1)]),
        "aurora": .init(180, [(0x022231, 0), (0x001122, 1)], .init(x: 0.04, y: 0.07, reach: CGSize(width: 1, height: 1.04), stops: [stop(0x147A61, 1, 0), stop(0x003732, 1, 0.51), stop(0x003732, 0, 0.9)])),
        "fire": .init(180, [(0x850416, 0), (0xB10A0A, 0.92)], .init(x: 1.16, y: 1.06, reach: CGSize(width: 0.42, height: 0.25), stops: [stop(0xFFDD7B, 1, 0), stop(0xEE3401, 1, 0.56), stop(0xEE3401, 0, 1)])),
        // The widget design leaves these four open. Their colours are those of the same lights in the app, a little deeper under
        // white words.
        "rose": .init(168, [(0xD6818A, 0), (0xE3999C, 0.32), (0xF4C7C3, 0.62), (0xFFF1E9, 0.9), (0xFBE0D9, 1)]),
        "mint": .init(196, [(0x54B097, 0), (0x7BC6AF, 0.32), (0xBFE8D8, 0.6), (0xF2FDF5, 0.9), (0xE5F8EE, 1)]),
        "tailwind": .init(155, [(0x033742, 0), (0x04394A, 0.5), (0x2A7A85, 0.85), (0x145661, 1)]),
        "stars": .init(160, [(0x040B20, 0), (0x071434, 0.32), (0x3A62B4, 0.66), (0x0D1F49, 0.9), (0x06122E, 1)]),
    ]
}

// MARK: Letters

/// Manrope for numbers and headings, Inter for words, each at the size the design gives it. Languages with letters that
/// neither has are set in the system's own (`Glances.ours`). Between the usual size and the largest ones, small words grow a little where they stand; for the
/// largest a face has another layout.
struct GlanceType: ViewModifier {
    var family: String, size: CGFloat, weight: CGFloat
    @Environment(\.legibilityWeight) private var legible
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.glanceScale) private var scale

    private var grown: CGFloat {
        guard size < 20 else { return size * scale }
        return size * scale * (type.isAccessibilitySize || type == .xxxLarge ? 1.15 : type == .xxLarge ? 1.1 : type == .xLarge ? 1.05 : 1)
    }
    func body(content: Content) -> some View {
        content.font(Self.font(family, grown, weight + (legible == .bold ? 150 : 0))).tracking(Glances.ours ? grown * (family == "Manrope" ? -0.045 : -0.02) : 0)
    }
    static func font(_ family: String, _ size: CGFloat, _ weight: CGFloat) -> Font {
        guard Glances.ours else { return .system(size: size, weight: weight >= 780 ? .heavy : weight >= 680 ? .bold : weight >= 580 ? .semibold : weight >= 480 ? .medium : .regular) }
        let made = UIFontDescriptor(fontAttributes: [.family: family]).addingAttributes([UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [NSNumber(value: 0x77676874): NSNumber(value: Double(min(weight, 900)))]])
        return Font(UIFont(descriptor: made, size: size))
    }
}
extension View {
    func glanceNumber(_ size: CGFloat, _ weight: CGFloat = 800) -> some View { modifier(GlanceType(family: "Manrope", size: size, weight: weight)) }
    func glanceText(_ size: CGFloat, _ weight: CGFloat) -> some View { modifier(GlanceType(family: "Inter", size: size, weight: weight)) }
}
