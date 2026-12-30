import SwiftUI

/// The shape of a way alone, north up, in the blue of every route: a workout with no place has no land of its own, and
/// asking for the ground under it would tell a public store where someone lives.
struct RouteMark: View {
    var way: [Point]
    var width: CGFloat = 3
    /// Drawn from its start to here, 0 to 1.
    var part: CGFloat = 1
    var body: some View {
        RouteShape(way: way).trim(from: 0, to: part)
            .stroke(Kit.accent, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            .accessibilityHidden(true)
    }
}

/// A way as large as it fits, in its own proportions. A hundred points are enough at any size it is shown.
struct RouteShape: Shape {
    var way: [Point]
    /// East is on the right in every language.
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    func path(in r: CGRect) -> Path {
        guard let from = way.first, way.count > 1 else { return Path() }
        let few = way.count <= 160 ? way : (0..<160).map { way[$0 * (way.count - 1) / 159] }
        let p = few.map { let o = $0.offset(from: from); return CGPoint(x: o.x, y: -o.y) }
        let box = p.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }
        // Twenty metres of standing about is not blown up into a shape.
        let k = min(r.width / max(box.width, 60), r.height / max(box.height, 60))
        return Path { path in path.addLines(p.map { CGPoint(x: r.midX + ($0.x - box.midX) * k, y: r.midY + ($0.y - box.midY) * k) }) }
    }
}
