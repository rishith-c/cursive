import SwiftUI

// What a week and a month out look like: a disc for each day, and blue bars.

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
