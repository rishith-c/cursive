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
    var ask: [Metric] = [], heroes: [Metric] = [], facts: [Metric] = [], more: [Metric] = []
    /// The fragment function of this mode's full-screen 3D world (docs/worlds.md), in a .txt of the same name beside it. See Look/World.swift.
    var world3D: String?
    /// Ribbons, for a mode whose world is not made yet.
    var landscape: (@Sendable (inout GraphicsContext, Scene) -> Void)?

    var id: String { world.name.lowercased() }
    var name: String { world.name }
    var ready: Bool { landscape != nil || world3D != nil }
    var paper: Color { Color(hex: world.paper) }
    var ink: Color { Color(hex: world.ink) }
    var muted: Color { Color(hex: world.muted) }
    var accent: Color { Color(hex: world.accent) }
    /// What the ball gives off in this mode.
    var light: SIMD3<Double> { name == "Run" ? Ball.green : accent.light }

    /// In the order the orb turns through them.
    static let all: [Mode] = Layout.it.modes.map { $0.name == "Run" ? .run($0) : Mode(world: $0) }
    static func named(_ id: String) -> Mode { all.first { $0.id == id } ?? all[0] }
}
