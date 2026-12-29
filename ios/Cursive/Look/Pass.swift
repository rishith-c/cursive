import SwiftUI

/// A member's pass: hills at first light, drawn in code, with the name on it and since when, and a torn edge like a ticket.
struct Pass: View {
    var name: String?
    var since: Date
    /// From the line it is torn at to its foot: room for the two lines there, at every text size.
    @ScaledMetric(relativeTo: .title) private var foot = 80.0
    var body: some View {
        let day = since.formatted(.dateTime.month(.wide).year())
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: "Cursive").font(Kit.font("Manrope", 28, 780, .title)).tracking(-1.5)
            Spacer(minLength: Spacing.x64)
            Text(name ?? tr("Member")).kitType(.heading, 750).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
            Text(name == nil ? tr("Since \(day)") : tr("Member since \(day)")).kitType(.secondary, 500).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
        }
        .foregroundStyle(Kit.ink).padding(.horizontal, Spacing.x24).padding(.vertical, Spacing.x16)
        // The sky and the hills keep their height over that line, so the name of the app never lands on the dark ones.
        .frame(maxWidth: .infinity, minHeight: 148 + foot, alignment: .leading)
        .background { Canvas { [foot] c, size in Self.draw(&c, size, foot) } }
        .clipShape(Torn(foot: foot))
        .accessibilityElement(children: .combine)
    }

    /// The ridges from the farthest to the nearest, on a picture 358 wide that is torn at 149: where each one turns.
    private static let ridges: [(turns: [(Double, Double)], top: String, foot: String, whole: Double)] = [
        ([(0, 99), (47, 91), (82, 86), (126, 83), (153, 96), (192, 101), (215, 98), (238, 107), (266, 111), (313, 96), (358, 92)], "#b4d3c9", "#b4d3c9", 1),
        ([(0, 81), (34, 80), (68, 98), (105, 109), (139, 103), (188, 118), (208, 115), (249, 104), (272, 101), (293, 96), (326, 79), (358, 70)], "#7fb3ac", "#7fb3ac", 1),
        ([(0, 120), (32, 119), (87, 96), (119, 98), (153, 111), (184, 118), (224, 122), (262, 124), (310, 108), (358, 90)], "#5c9a9b", "#5c9a9b", 1),
        ([(0, 85), (46, 98), (70, 107), (122, 119), (161, 130), (203, 136), (231, 131), (250, 118), (300, 100), (358, 82)], "#43858a", "#43858a", 1),
        ([(0, 105), (42, 113), (86, 121), (135, 134), (181, 140), (221, 133), (264, 125), (313, 107), (358, 97)], "#1f5a5b", "#0d3438", 1),
        ([(0, 131), (64, 142), (145, 162), (222, 146), (294, 120), (358, 111)], "#0d3438", "#0d3438", 1),
    ]
    private static func draw(_ c: inout GraphicsContext, _ size: CGSize, _ foot: Double) {
        let k = size.width / 358, sky = [("#8fc6dc", 0), ("#c3e3e8", 0.25), ("#eaf1e2", 0.46), ("#f7ecc9", 0.66)].map { Gradient.Stop(color: Color(hex: $0.0), location: $0.1) }
        c.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(stops: sky), startPoint: CGPoint(x: size.width * 0.44, y: 0), endPoint: CGPoint(x: size.width * 0.56, y: size.height)))
        // However tall it grows with the words, the land keeps its shape and stands on the torn line.
        c.translateBy(x: 0, y: size.height - foot - 149 * k); c.scaleBy(x: k, y: k)
        c.fill(Path(ellipseIn: CGRect(x: 230, y: 52, width: 66, height: 66)), with: .linearGradient(Gradient(colors: [Color(hex: "#fffefa"), Color(hex: "#ffedb6")]), startPoint: CGPoint(x: 263, y: 52), endPoint: CGPoint(x: 263, y: 118)))
        for r in ridges {
            let turns = r.turns.map { CGPoint(x: $0.0, y: $0.1) }
            var hill = Path(); hill.move(to: turns[0])
            for (a, b) in zip(turns.dropFirst(), turns.dropFirst(2)) { hill.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), control: a) }
            hill.addLine(to: turns.last!); hill.addLine(to: CGPoint(x: 358, y: 900)); hill.addLine(to: CGPoint(x: 0, y: 900)); hill.closeSubpath()
            c.fill(hill, with: .linearGradient(Gradient(colors: [Color(hex: r.top), Color(hex: r.foot)].map { $0.opacity(r.whole) }), startPoint: CGPoint(x: 179, y: 100), endPoint: CGPoint(x: 179, y: 200)))
        }
        c.stroke(Path { $0.move(to: CGPoint(x: 20, y: 149)); $0.addLine(to: CGPoint(x: 338, y: 149)) }, with: .color(.white.opacity(0.35)), style: StrokeStyle(lineWidth: 1, dash: [3, 5]))
    }
}

/// Round corners, and half a hole in either side where a ticket is torn.
private struct Torn: Shape {
    var foot: Double
    func path(in r: CGRect) -> Path {
        let y = r.maxY - foot
        var holes = Path()
        for x in [r.minX, r.maxX] { holes.addEllipse(in: CGRect(x: x - 9, y: y - 9, width: 18, height: 18)) }
        return Path(roundedRect: r, cornerRadius: Kit.radius, style: .continuous).subtracting(holes)
    }
}
