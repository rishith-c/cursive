import SwiftUI

extension GraphicsContext {
    func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ style: GraphicsContext.Shading) {
        fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: style)
    }
    func ring(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ colour: Color, _ width: CGFloat) {
        stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(colour), lineWidth: width)
    }
}

/// A canvas in page points.
struct Art: View {
    @Environment(\.k) var k
    var draw: (inout GraphicsContext) -> Void
    var body: some View {
        Canvas { c, _ in c.scaleBy(x: k, y: k); draw(&c) }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

func gauss(_ values: [Double], at centre: Double, sigma: Double) -> Double {
    var sum = 0.0, weight = 0.0
    for i in max(0, Int(centre - 4 * sigma))...min(values.count - 1, Int(ceil(centre + 4 * sigma))) {
        let w = exp(-0.5 * pow((Double(i) - centre) / sigma, 2))
        sum += values[i] * w; weight += w
    }
    return sum / weight
}

/// One measured line as a ribbon: the front edge is the data, the strands behind it are smoother and smoother versions.
struct Trace: View, Equatable {
    var values: [Double], height: CGFloat, colour: Color, reversed = false

    /// Height of the front edge at every value.
    static func edge(_ values: [Double], _ height: CGFloat, _ reversed: Bool) -> [Double] {
        let lo = values.min() ?? 0, hi = values.max() ?? 0
        return values.map { hi - lo < 0.0001 ? height / 2 : height * (reversed ? $0 - lo : hi - $0) / (hi - lo) }
    }
    var body: some View {
        Art { c in
            let points = Self.edge(values, height, reversed)
            guard points.count > 1 else { return }
            for j in stride(from: 58, through: 0, by: -1) {
                let u = Double(j) / 58, sigma = 0.16 + u * 6
                var p = Path()
                for i in points.indices {
                    let x = 393 * Double(i) / Double(points.count - 1)
                    let y = gauss(points, at: Double(i), sigma: sigma) + u * height * (0.19 + 0.16 * sin(x * 0.04 - 3 * u))
                    i == 0 ? p.move(to: CGPoint(x: x, y: y)) : p.addLine(to: CGPoint(x: x, y: y))
                }
                c.opacity = j == 0 ? 0.86 : 0.036 + 0.16 * pow(cos(u * 4.1), 6)
                c.stroke(p, with: .color(colour), lineWidth: j == 0 ? 1.15 : 0.63)
            }
        }
    }
}

/// The thin fan that passes behind the orb on Ask, with the green haze around it.
func air(_ c: inout GraphicsContext, _ phase: Double, accent: Color) {
    c.fill(Path(CGRect(x: -40, y: 0, width: 473, height: 443)), with: .radialGradient(
        Gradient(stops: [.init(color: accent.opacity(0.2), location: 0), .init(color: accent.opacity(0.09), location: 0.66), .init(color: accent.opacity(0), location: 1)]),
        center: CGPoint(x: 191, y: 219), startRadius: 55, endRadius: 200))
    for i in 0...90 {
        let u = Double(i) / 90, wind = 16 * sin(phase + 2 * u) - 16 * sin(2 * u)
        var p = Path()
        p.move(to: CGPoint(x: -4, y: 197 + 68 * u + wind))
        p.addCurve(to: CGPoint(x: 147, y: 195 + 68 * u), control1: CGPoint(x: 45, y: 219 + 46 * u - wind), control2: CGPoint(x: 62, y: 149 + 38 * u + wind))
        p.addCurve(to: CGPoint(x: 397, y: 170 + 72 * u + wind), control1: CGPoint(x: 262, y: 297 - 116 * u), control2: CGPoint(x: 303, y: 149 + 108 * u - wind))
        c.opacity = 0.036 + 0.30 * pow(abs(cos(.pi * u)), 14)
        c.stroke(p, with: .color(accent), lineWidth: 0.55)
    }
    c.opacity = 1
}

/// A route drawn from its real points, as the ribbon loop from the design.
struct Loop: View {
    var points: [Point], box: CGRect
    var body: some View {
        Art { c in
            guard let first = points.first else { return }
            let flat = points.map { $0.offset(from: first) }
            let xs = flat.map(\.x), ys = flat.map(\.y)
            let w = max(1, xs.max()! - xs.min()!), h = max(1, ys.max()! - ys.min()!), s = min(box.width / w, box.height / h)
            func place(_ p: (x: Double, y: Double)) -> CGPoint {
                CGPoint(x: box.midX + (p.x - xs.min()! - w / 2) * s, y: box.midY - (p.y - ys.min()! - h / 2) * s)
            }
            var line = Path(); line.addLines(flat.map(place))
            for _ in 0..<29 {
                c.stroke(line, with: .color(Color(hex: "#0b6b45").opacity(0.26)), style: StrokeStyle(lineWidth: 0.96, lineJoin: .round))
                c.translateBy(x: 0.29, y: -0.26)
            }
        }
    }
}
