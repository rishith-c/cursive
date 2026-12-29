import SwiftUI

// What a week, a streak and a month out look like: a ring, a flame, and small skies in the light of each day.

extension SkyLook {
    /// The light of a moment over a place: before dawn, the low sun of a morning or an evening, or full day. Nobody kept what
    /// the weather was, so no more is said than the sun knows.
    static func light(_ at: Date, lat: Double, lon: Double) -> SkyLook {
        let sun = Sun.altitude(at: at, lat: lat, lon: lon)
        return sun < -8 ? .night : sun > 8 ? .clear : Sun.altitude(at: at + 600, lat: lat, lon: lon) > sun ? .fog : .colour
    }
    /// The same light, deeper: 4.5:1 behind a white number, and a thin bar of it stands out on paper.
    var deep: LinearGradient {
        let hex = switch self {
        case .night: ["#10263c", "#24486a", "#4a7a96"]
        case .colour: ["#4b5670", "#84586a", "#b96a72"]
        case .fog: ["#275579", "#416984", "#a57562"]
        default: ["#144e6a", "#28677c", "#66958e"]
        }
        return LinearGradient(stops: zip(hex, [0, 0.61, 1]).map { .init(color: Color(hex: $0), location: $1) }, startPoint: UnitPoint(x: 0.38, y: 0), endPoint: UnitPoint(x: 0.62, y: 1))
    }
}

extension Outing {
    /// The light it was out in, halfway through.
    var light: SkyLook { latitude == 0 && longitude == 0 ? .clear : .light(start + elapsed / 2, lat: latitude, lon: longitude) }
}

/// This week as a ring with a part for each day of the goal, deep water into sea glass over the days that are done. Without a goal it
/// is pale, with a plus.
struct WeekRing: View {
    var done: Int
    var goal: Int?
    private static let colours = ["#1f5f78", "#34788c", "#4a919d", "#5fabac", "#73c8bf", "#86e4d5"].map { Color(hex: $0) }
    private static let pale = Kit.paper.opacity(0.8), line = StrokeStyle(lineWidth: 15, lineCap: .round)
    /// Half the room between two parts, in degrees: their round ends take most of it.
    private static let gap = 11.5

    var body: some View {
        ZStack {
            if let goal {
                let step = 360 / Double(goal), full = min(done, goal)
                ForEach(0..<goal, id: \.self) { i in
                    Arc(from: Double(i) * step + Self.gap, to: Double(i + 1) * step - Self.gap)
                        .stroke(i < full ? AnyShapeStyle(Self.sweep(to: Double(full) * step - Self.gap)) : AnyShapeStyle(Self.pale), style: Self.line)
                }
                Text("\(Text("\(done)").font(Self.digits(38, 780)).tracking(3))\(Text("/").font(Self.digits(28, 400)).foregroundStyle(Color(hex: "#59645f")).tracking(3))\(Text("\(goal)").font(Self.digits(27, 700)).foregroundStyle(Color(hex: "#495650")))")
                    .foregroundStyle(Kit.ink)
            } else {
                Circle().stroke(Self.pale, style: Self.line)
                Image(systemName: "plus").font(.system(size: 34, weight: .regular)).foregroundStyle(Kit.ink)
            }
        }
        .frame(width: 106, height: 106).frame(width: 128, height: 128).accessibilityHidden(true)
    }
    /// From the first part to the end of the last one done. Where the circle closes there is a gap, so its seam is never seen.
    private static func sweep(to end: Double) -> AngularGradient {
        let all = colours.enumerated().map { Gradient.Stop(color: $1, location: (gap + (end - gap) * Double($0) / Double(colours.count - 1)) / 360) }
        return AngularGradient(stops: [.init(color: colours[0], location: 0)] + all + [.init(color: colours[colours.count - 1], location: 1)], center: .center, angle: .degrees(-90))
    }
    /// Numbers in a drawing: they are large already and do not follow the text size.
    fileprivate static func digits(_ size: CGFloat, _ weight: CGFloat) -> Font { Font(Kit.uiFont("Manrope", size, weight)) }

    /// A part of a circle, in degrees from the top.
    private struct Arc: Shape {
        var from: Double, to: Double
        func path(in r: CGRect) -> Path {
            Path { $0.addArc(center: CGPoint(x: r.midX, y: r.midY), radius: min(r.width, r.height) / 2, startAngle: .degrees(from - 90), endAngle: .degrees(to - 90), clockwise: false) }
        }
    }
}

/// The days in a row: a flame with their number in its heart. While there are none it is pale.
struct StreakFlame: View {
    var days: Int
    /// A flame that is out, on the ground it stands on.
    var pale = Kit.paper.opacity(0.8)
    /// Where the number stands beside it, the flame has none.
    var counts = true
    private static let fire = LinearGradient(stops: zip(["#1f5f78", "#3f8793", "#5fabac", "#74cabf", "#86e4d5"], [0, 0.25, 0.52, 0.78, 1]).map { .init(color: Color(hex: $0), location: $1) },
                                             startPoint: UnitPoint(x: 0.34, y: 0.03), endPoint: UnitPoint(x: 0.62, y: 0.97))
    var body: some View {
        Flame().fill(days > 0 ? AnyShapeStyle(Self.fire) : AnyShapeStyle(pale), style: FillStyle(eoFill: true)).aspectRatio(1, contentMode: .fit)
            .overlay {
                if counts {
                    Text("\(days)").font(WeekRing.digits(35, 800)).tracking(-1.5).foregroundStyle(days > 0 ? Kit.ink : Kit.soft)
                        .lineLimit(1).minimumScaleFactor(0.4).frame(width: 46).offset(y: 18)
                }
            }
            .accessibilityHidden(true)
    }

    /// Drawn on 128 by 128: the flame, and in it the hole.
    private struct Flame: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            func run(_ start: (Double, Double), _ curves: [(Double, Double, Double, Double, Double, Double)]) {
                p.move(to: CGPoint(x: start.0, y: start.1))
                for c in curves { p.addCurve(to: CGPoint(x: c.4, y: c.5), control1: CGPoint(x: c.0, y: c.1), control2: CGPoint(x: c.2, y: c.3)) }
                p.closeSubpath()
            }
            run((65, 2), [(69, 22, 51, 31, 51, 45), (51, 50, 53, 53, 56, 56), (61, 43, 76, 39, 80, 22), (87, 29, 93, 39, 94, 50), (101, 47, 104, 41, 105, 36), (114, 49, 118, 61, 118, 76),
                          (118, 104, 95, 125, 64, 125), (33, 125, 10, 104, 10, 76), (10, 56, 22, 41, 38, 27), (36, 42, 39, 47, 42, 50), (41, 28, 51, 14, 65, 2)])
            run((64, 50), [(56, 62, 36, 67, 36, 85), (36, 101, 48, 112, 64, 112), (80, 112, 92, 101, 92, 85), (92, 72, 85, 63, 77, 58), (77, 64, 74, 68, 71, 70), (72, 62, 70, 56, 64, 50)])
            return p.applying(CGAffineTransform(translationX: r.minX, y: r.minY).scaledBy(x: r.width / 128, y: r.height / 128))
        }
    }
}

/// A day of this week as its own small sky with a check on it, or clear where nobody was out. Today has a ring.
struct DayDisc: View {
    var light: SkyLook?
    var today = false
    var body: some View {
        ZStack {
            if let light {
                Circle().fill(light.gradient)
                Image(systemName: "checkmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
            } else { Circle().fill(Kit.paper.opacity(0.54)).strokeBorder(Kit.ink.opacity(0.08)) }
        }
        .frame(width: 40, height: 40).padding(Spacing.x4).overlay { if today { Circle().strokeBorder(Kit.ink, lineWidth: 2) } }
        .accessibilityHidden(true)
    }
}

/// How far, one day or month beside the other: a bar in the light of the longest outing of each, a dot where there was none.
struct SkyBars: View {
    struct Slot {
        /// Under it, where it has one.
        var name: String?
        /// Of the longest bar, 0 to 1. Without GPS it is 0, and still a day out.
        var part = 0.0
        var light: SkyLook?
    }
    var slots: [Slot]
    var width: CGFloat
    private static let tall: CGFloat = 120

    var body: some View {
        HStack(spacing: 0) {
            ForEach(slots.indices, id: \.self) { i in
                VStack(spacing: Spacing.x12) {
                    Group {
                        if let light = slots[i].light { Capsule().fill(light.deep).frame(width: width, height: max(width, Self.tall * slots[i].part)) }
                        else { Circle().fill(Color(hex: "#d8ddd9")).frame(width: 7, height: 7) }
                    }
                    .frame(height: Self.tall, alignment: .bottom)
                    // Wider than its bar: it goes over the ones beside it, which have none.
                    Text(slots[i].name ?? " ").font(Kit.font("Manrope", 13, 620, .footnote)).foregroundStyle(Kit.muted).fixedSize().frame(width: 1)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

/// How far something is that takes long: a thin line that fills.
struct FarLine: View {
    /// Of the whole, 0 to 1.
    var part: Double
    var body: some View {
        GeometryReader { g in
            Capsule().fill(Kit.ink.opacity(0.08)).overlay(alignment: .leading) { Capsule().fill(Kit.deep).frame(width: max(8, g.size.width * min(1, part))) }
        }
        .frame(height: 8).accessibilityHidden(true)
    }
}
