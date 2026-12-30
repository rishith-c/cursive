import SwiftUI

/// The skies of Cursive: what a morning is going to be like, as its own small sky. They stand for the days on Home, for the
/// weather of a place and behind the badges.
enum SkyLook: String, Hashable, Sendable, CaseIterable {
    /// Fog below a summit, colour, clear, cloud, rain, snow, storm, and the hours before light.
    case fog, colour, clear, cloud, rain, snow, storm, night

    /// From the top down. Dark enough behind the sign in the middle for white at 3:1.
    var stops: [(at: Double, colour: Color)] {
        switch self {
        case .fog: [(0, Color(hex: "#2f5f85")), (0.52, Color(hex: "#6c93ab")), (0.8, Color(hex: "#eeb39b")), (1, Color(hex: "#ffd39b"))]
        case .colour: [(0, Color(hex: "#3f5f7a")), (0.36, Color(hex: "#9b7f86")), (0.7, Color(hex: "#e28a62")), (1, Color(hex: "#ffc874"))]
        case .clear: [(0, Color(hex: "#236a99")), (0.56, Color(hex: "#4f9bcb")), (1, Color(hex: "#bde3ed"))]
        case .cloud: [(0, Color(hex: "#4b687e")), (0.56, Color(hex: "#7993a2")), (1, Color(hex: "#c3cfce"))]
        case .rain: [(0, Color(hex: "#2d495e")), (0.56, Color(hex: "#5c7586")), (1, Color(hex: "#a5b7be"))]
        case .snow: [(0, Color(hex: "#5b7b93")), (0.56, Color(hex: "#7f9db1")), (1, Color(hex: "#e6eef0"))]
        case .storm: [(0, Color(hex: "#22323f")), (0.56, Color(hex: "#43586a")), (1, Color(hex: "#8a9aa3"))]
        case .night: [(0, Color(hex: "#10263c")), (0.56, Color(hex: "#27506f")), (1, Color(hex: "#5b8ba3"))]
        }
    }
    var gradient: LinearGradient {
        LinearGradient(stops: stops.map { .init(color: $0.colour, location: $0.at) }, startPoint: UnitPoint(x: 0.38, y: 0), endPoint: UnitPoint(x: 0.62, y: 1))
    }
    var icon: String {
        switch self {
        case .fog: "cloud.fog"; case .colour: "sun.horizon"; case .clear: "sun.max"; case .cloud: "cloud"
        case .rain: "cloud.rain"; case .snow: "cloud.snow"; case .storm: "cloud.bolt.rain"; case .night: "moon.stars"
        }
    }
}

extension BestMornings.Morning {
    /// Its sky as drawn.
    var look: SkyLook {
        switch sight {
        case .aboveClouds: .fog; case .colour: .colour; case .clear: .clear
        case .none: rain == true ? .rain : .cloud
        }
    }
}

/// One small round sky with its sign.
struct SkyDisc: View {
    var look: SkyLook
    var size: CGFloat = 52
    var body: some View {
        Circle().fill(look.gradient).frame(width: size, height: size)
            .overlay { Image(systemName: look.icon).font(.system(size: size * 0.42, weight: .regular)).foregroundStyle(.white) }
            .accessibilityHidden(true)
    }
}

/// The next days side by side, a small sky for each, the chosen ones ringed: the same row on Home and on Best mornings.
struct DayStrip: View {
    var each: [BestMornings.Morning]
    /// The morning to keep in sight, by its id.
    var seen: String?
    var on: (BestMornings.Morning) -> Bool
    var faint: (BestMornings.Morning) -> Bool = { _ in false }
    var name: (BestMornings.Morning) -> String
    var said: (BestMornings.Morning) -> String
    var choose: (BestMornings.Morning) -> Void
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ScrollViewReader { row in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.x8) {
                    ForEach(each) { m in
                        let on = on(m)
                        Button { choose(m); Haptics.play(.tick) } label: {
                            VStack(spacing: Spacing.x8) {
                                SkyDisc(look: m.look).padding(Spacing.x4).overlay(Circle().strokeBorder(on ? Kit.ink : .clear, lineWidth: 2)).opacity(faint(m) ? 0.35 : 1)
                                Text(name(m)).kitType(.fine, on ? 700 : 500).foregroundStyle(on ? Kit.ink : Kit.soft).lineLimit(1)
                            }
                            .frame(minWidth: 62).contentShape(.rect)
                        }
                        .buttonStyle(Pressed())
                        .accessibilityElement(children: .ignore).accessibilityLabel(said(m))
                        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("day")
                    }
                }
                .padding(.horizontal, Spacing.x16)
            }
            // At first only as far as it takes to see it: the row starts with the next day where it can.
            .onChange(of: seen, initial: true) { old, new in if let new { withAnimation(still || old == new ? nil : .easeInOut(duration: 0.25)) { row.scrollTo(new, anchor: old == new ? nil : .center) } } }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("mornings")
    }
}

/// The sky over the top of a page, running into paper: the look somebody wears, or that of the weather and the hour the page
/// speaks of. Light enough for ink all the way down, also where the look itself is a dark one: a page that gives its first
/// words and signs the ink of the look takes `Wardrobe.shared.ground` in its place.
struct SkyGround: View {
    var look: SkyLook?
    var body: some View {
        if let look {
            LinearGradient(stops: zip(look.page, [0, 0.25, 0.54, 0.74]).map { .init(color: $0, location: $1) } + [.init(color: Kit.paper, location: 1)], startPoint: .top, endPoint: .bottom).accessibilityHidden(true)
        } else { ThemeGround(theme: Wardrobe.shared.background, pale: true) }
    }
}

extension LinearGradient {
    /// The same blue on a small round sign, deep enough in the middle for a white one at 3:1.
    static let blue = LinearGradient(colors: [Color(hex: "#1470F0"), Color(hex: "#6DB9FF")], startPoint: .top, endPoint: .bottom)
}

/// The app's own ground: the clear blue of a high sky, brightest at the horizon, where it becomes paper.
struct Ground: View {
    var body: some View {
        LinearGradient(stops: [(0, "#3D97FF"), (0.18, "#62B1FF"), (0.42, "#A0D6FF"), (0.66, "#D9F0FF"), (0.86, "#F7FBFF"), (1, "#FFFFFF")].map { .init(color: Color(hex: $0.1), location: $0.0) }, startPoint: .top, endPoint: .bottom).accessibilityHidden(true)
    }
}

extension SkyLook {
    fileprivate var page: [Color] {
        let hex = switch self {
        case .fog, .colour: ["#b3d5e8", "#d5e3e8", "#f6e0d4", "#ffeed6"]
        case .clear: ["#62B1FF", "#A0D6FF", "#D9F0FF", "#F7FBFF"]
        case .cloud: ["#b3c4d2", "#ccd6e0", "#e5eaef", "#f5f7f9"]
        case .rain: ["#94a9bb", "#b5c5d2", "#d9e1e8", "#f1f4f7"]
        case .snow: ["#c4d8e9", "#dbe7f1", "#edf3f8", "#f9fbfd"]
        case .storm: ["#8c9dae", "#aebcc9", "#d3dbe2", "#eef1f4"]
        case .night: ["#8ea6c4", "#b7c8dc", "#dfe5ec", "#f4f6f8"]
        }
        return hex.map { Color(hex: $0) }
    }
}

extension TrailHour {
    /// The sky of this hour over a place.
    func look(lat: Double, lon: Double) -> SkyLook {
        if thunder { return .storm }
        if snowCM >= 0.1 { return .snow }
        if rain >= 0.4 || rainMM >= 0.2 { return .rain }
        if cloud >= 0.75 { return .cloud }
        let high = Sun.altitude(at: date, lat: lat, lon: lon)
        return high < -8 ? .night : high < 8 ? .colour : .clear
    }
}
