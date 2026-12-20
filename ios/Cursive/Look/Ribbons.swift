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

/// The line is drawn from left to right when it appears.
private struct Drawn: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var done = 0.0
    var after: Double
    func body(content: Content) -> some View {
        content.mask { Rectangle().padding(-40).scaleEffect(x: still ? 1 : done, anchor: .leading) }
            .onAppear { withAnimation(.timingCurve(0.52, 0.12, 0.58, 0.79, duration: 0.95).delay(after)) { done = 1 } }
    }
}
extension View {
    func drawn(after: Double = 0.35) -> some View { modifier(Drawn(after: after)) }
}
