import SwiftUI

extension Mode {
    static func run(_ world: Layout.World) -> Mode {
        Mode(world: world, material: .leaf,
             ask: [.sleep, .resting, .week],
             heroes: [.distance, .pace],
             facts: [.time, .heart, .climb, .remaining],
             more: [.cadence, .averagePace, .lastSplit, .gps],
             landscape: hills)
    }
}

private let shades = Gradient(stops: [("#75b98d", 0), ("#0b6b45", 0.19), ("#06281a", 0.39), ("#0c582f", 0.49), ("#3fae6a", 0.67), ("#288050", 0.87), ("#7ebc93", 1)]
    .map { .init(color: Color(hex: $0.0), location: $0.1) })

/// The run as hills. Your real heights set the shape; every strand meets at your feet, and the wind moves the rest.
private let hills: @Sendable (inout GraphicsContext, Scene) -> Void = { c, scene in
    let heights = scene.heights
    guard heights.count > 1 else { return }
    let width = 393.0, ground = 486.0, last = Double(heights.count - 1)
    let marker = min(width - 12, max(12, Double(scene.at) / last * width))
    // A hilly run is drawn lower so it fits. A flat run is never drawn taller than it is.
    let scale = min(1, 64 / max(1, heights.max()! - heights.min()!))
    let xs = Array(stride(from: 0.0, through: width + 2, by: 3))
    let layers = [2.3, 5.7, 10.8].map { sigma in
        let anchor = gauss(heights, at: marker / width * last, sigma: sigma)
        return xs.map { (gauss(heights, at: min(last, $0 / width * last), sigma: sigma) - anchor) * scale }
    }
    for i in 0...106 {
        let u = Double(i) / 106
        var p = Path()
        for (n, x) in xs.enumerated() {
            let free = 1 - exp(-pow((x - marker) / 45, 2))
            let h = u < 0.5 ? layers[0][n] + (layers[1][n] - layers[0][n]) * u * 2 : layers[1][n] + (layers[2][n] - layers[1][n]) * (u * 2 - 1)
            let sweep = 25 * sin(x * 0.033 - u * 3.7 - scene.time) + 13 * sin(x * 0.057 + u * 5.2 - scene.time)
            let y = ground - h * (3 - u * 1.76) + free * (u * 14 + sweep + 12 * sin(u * 4.6 - x * 0.022 + scene.time))
            let soft = y <= 502 ? y : 502 + 42 * tanh((y - 502) / 42)
            n == 0 ? p.move(to: CGPoint(x: x, y: soft)) : p.addLine(to: CGPoint(x: x, y: soft))
        }
        c.opacity = 0.049 + 0.24 * pow(cos(u * 4.7 + 0.2), 6)
        c.stroke(p, with: .linearGradient(shades, startPoint: .zero, endPoint: CGPoint(x: width, y: 0)), lineWidth: 0.76)
    }
    c.opacity = 1
    c.fill(Path(CGRect(x: marker - 1.4, y: ground - 50, width: 2.8, height: 107)), with: .color(.now))
    c.disc(marker, ground, 6.5, .color(.paper))
    c.disc(marker, ground, 4.5, .color(.now))
}
