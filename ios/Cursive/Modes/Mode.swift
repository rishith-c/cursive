import SwiftUI

/// A number a screen can show. LiveRun and AppModel supply the value, or nil when the phone does not know it.
enum Metric: Sendable {
    case distance, pace, time, heart, climb, remaining, cadence, averagePace, lastSplit, gps   // during a run
    case sleep, resting, week                                                                  // before it
}

/// What a landscape needs to draw itself.
struct Scene: Sendable {
    var time = 0.0              // radians, drifts slowly
    var heights: [Double] = []  // evenly spaced along the run, in feet
    var at = 0                  // where you are in `heights`
}

/// One sport. Each finished mode is one file in this folder that fills in this type; the screens are shared.
struct Mode: Identifiable, Sendable {
    var world: Layout.World
    var material: Material
    var ask: [Metric] = [], heroes: [Metric] = [], facts: [Metric] = [], more: [Metric] = []
    /// The fragment function of this mode's full-screen 3D world (docs/worlds.md), in a .txt of the same name beside it. See Look/World.swift.
    var world3D: String?
    /// Ribbons, for a mode whose world is not made yet.
    var landscape: (@Sendable (inout GraphicsContext, Scene) -> Void)?
    /// Painted over the paper in onboarding.
    var backdrop: (@Sendable (inout GraphicsContext, Double) -> Void)?

    var id: String { world.name.lowercased() }
    var name: String { world.name }
    var ready: Bool { landscape != nil || world3D != nil }
    var paper: Color { Color(hex: world.paper) }
    var ink: Color { Color(hex: world.ink) }
    var muted: Color { Color(hex: world.muted) }
    var accent: Color { Color(hex: world.accent) }

    /// In the order the orb turns through them.
    static let all: [Mode] = Layout.it.modes.map { $0.name == "Run" ? .run($0) : soon($0) }
    static func named(_ id: String) -> Mode { all.first { $0.id == id } ?? all[0] }

    /// Only a colour world until its design passes.
    private static func soon(_ w: Layout.World) -> Mode {
        let light = Color(hex: w.light), accent = Color(hex: w.accent), shadow = Color(hex: w.shadow)
        switch w.name {
        case "Night": return Mode(world: w, material: .moon(light: light, accent: accent, shadow: shadow))
        case "Swim": return Mode(world: w, material: .water, backdrop: water)
        default: return Mode(world: w, material: .glow(light: light, accent: accent, shadow: shadow))
        }
    }

    private static let water: @Sendable (inout GraphicsContext, Double) -> Void = { c, t in
        c.fill(Path(CGRect(x: -100, y: -50, width: 593, height: 952)), with: .linearGradient(
            Gradient(stops: [.init(color: Color(hex: "#025a97"), location: 0), .init(color: Color(hex: "#089dc2"), location: 0.19),
                             .init(color: Color(hex: "#035697"), location: 0.38), .init(color: Color(hex: "#03113f"), location: 1)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: 852)))
        for j in 0..<24 {
            let j = Double(j), a = j * 21 - 50 + sin(t + j) * 18
            c.fill(Path { $0.addLines([CGPoint(x: a, y: 132), CGPoint(x: a + 19, y: 132), CGPoint(x: a * 2 - 156, y: 500)]) }, with: .color(Color(hex: "#bcf9ff").opacity(0.035)))
        }
        for j in 0..<48 {
            let j = Double(j)
            c.stroke(Path { p in
                p.addLines(stride(from: -3.0, through: 396, by: 3).map { CGPoint(x: $0, y: 140 + j * 0.79 + 8 * sin($0 / 39 + t + j * 0.078) + 5 * cos($0 / 17 - t + j * 0.19)) })
            }, with: .color(Color(hex: "#ddffff").opacity(0.22)), lineWidth: 0.7)
        }
        for j in 0..<35 {
            let d = Double(j)
            c.ring(195 + 185 * sin(d * 16), 450 - (d * 59 + 42 * t).truncatingRemainder(dividingBy: 260), CGFloat(1 + j % 5), Color(hex: "#bbf8ff").opacity(0.5), 0.8)
        }
    }
}
