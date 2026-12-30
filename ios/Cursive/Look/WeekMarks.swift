import SwiftUI

// What a week, the days in a row and a month out look like: marks on a line, one number, and blue bars.

extension SkyLook {
    /// The light of a moment over a place: before dawn, the low sun of a morning or an evening, or full day. Nobody kept what
    /// the weather was, so no more is said than the sun knows.
    static func light(_ at: Date, lat: Double, lon: Double) -> SkyLook {
        let sun = Sun.altitude(at: at, lat: lat, lon: lon)
        return sun < -8 ? .night : sun > 8 ? .clear : Sun.altitude(at: at + 600, lat: lat, lon: lon) > sun ? .fog : .colour
    }
}

extension Outing {
    /// The light it was out in, halfway through.
    var light: SkyLook { latitude == 0 && longitude == 0 ? .clear : .light(start + elapsed / 2, lat: latitude, lon: longitude) }
}

/// The days in a row: one large number and its name beside it, and whatever is said of it below.
struct DayCount<Under: View>: View {
    var days: Int
    @ViewBuilder var under: Under
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x4)) : AnyLayout(HStackLayout(spacing: Spacing.x12))) {
            Text("\(days)").font(Kit.font("Manrope", 64, 680, .largeTitle)).tracking(-3.6).monospacedDigit().contentTransition(.numericText())
                .lineLimit(1).minimumScaleFactor(0.5).fixedSize(horizontal: false, vertical: true).padding(.vertical, -Spacing.x8)
            VStack(alignment: .leading, spacing: 0) {
                Text(tr("Day streak")).font(Kit.font("Manrope", 21, 700, .title3)).tracking(Tongue.latin ? -0.8 : 0)
                under
            }
        }
    }
}

/// The seven days of a week as marks on one line: broad and blue for a day out, thin and pale for one without. On today stands
/// a ring, and the first outing of the day fills it.
struct WeekMarks: View {
    struct Day: Identifiable, Equatable { var name: String, out: Bool, today: Bool; var id: String { name } }
    var days: [Day]
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        HStack(spacing: Spacing.x4) {
            ForEach(days) { d in
                VStack(spacing: Spacing.x4) {
                    Text(d.name).kitType(.fine, d.today ? 700 : d.out ? 600 : 500).foregroundStyle(d.today ? Kit.accent : d.out ? Kit.ink : Kit.soft).lineLimit(1).minimumScaleFactor(0.7)
                    Capsule().fill(d.out ? Kit.accent : Kit.ink.opacity(0.16)).frame(maxWidth: 40).frame(height: d.out ? 5 : 3)
                        .overlay { if d.today { Circle().fill(d.out ? Kit.accent : Kit.paper).stroke(Kit.accent, lineWidth: 2).frame(width: 10, height: 10).background { Circle().fill(Kit.paper).frame(width: 18, height: 18) } } }
                        .frame(height: 20)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .animation(still ? nil : .easeOut(duration: 0.3), value: days)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}
extension [OutDay] {
    /// The week as its marks.
    func marks(now: Date) -> [WeekMarks.Day] { map { .init(name: $0.date.formatted(.dateTime.weekday(.abbreviated)), out: !$0.efforts.isEmpty, today: Calendar.current.isDate($0.date, inSameDayAs: now)) } }
}

/// A day of this week: blue with a check where somebody was out, and clear where nobody was. Today has a ring.
struct DayDisc: View {
    var out: Bool
    var today = false
    var body: some View {
        ZStack {
            if out {
                Circle().fill(Kit.accent)
                Image(systemName: "checkmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(Kit.onAccent)
            } else { Circle().fill(Kit.paper.opacity(0.6)).strokeBorder(Kit.ink.opacity(0.1)) }
        }
        .frame(width: 40, height: 40).padding(Spacing.x4).overlay { if today { Circle().strokeBorder(Kit.accent, lineWidth: 2) } }
        .accessibilityHidden(true)
    }
}

/// How far, one day or month beside the other: a blue bar, and a dot where there was none.
struct DayBars: View {
    struct Slot {
        /// Under it, where it has one.
        var name: String?
        /// Of the longest bar, 0 to 1. Without GPS it is 0, and still a day out.
        var part = 0.0
        /// Somebody was out.
        var out = false
    }
    var slots: [Slot]
    var width: CGFloat
    private static let tall: CGFloat = 120

    var body: some View {
        HStack(spacing: 0) {
            ForEach(slots.indices, id: \.self) { i in
                VStack(spacing: Spacing.x12) {
                    Group {
                        if slots[i].out { Capsule().fill(Kit.accent).frame(width: width, height: max(width, Self.tall * slots[i].part)) }
                        else { Circle().fill(Kit.ink.opacity(0.16)).frame(width: 7, height: 7) }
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
            Capsule().fill(Kit.ink.opacity(0.08)).overlay(alignment: .leading) { Capsule().fill(Kit.accent).frame(width: max(8, g.size.width * min(1, part))) }
        }
        .frame(height: 8).accessibilityHidden(true)
    }
}
