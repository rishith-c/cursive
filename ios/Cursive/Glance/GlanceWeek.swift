import SwiftUI
import WidgetKit

/// The days in a row, large, and the days of this week under them.
struct GlanceWeek: View {
    var face: Glances.WeekFace, size: Glances.Size
    @Environment(\.glanceWay) private var way
    @Environment(\.glanceLook) private var look
    @Environment(\.dynamicTypeSize) private var type

    private var ink: GlanceInk { GlanceInk(look, way) }
    private var big: Bool { type.isAccessibilitySize }

    var body: some View {
        switch face {
        case .blank(let why): GlanceBlank(kind: .week, why: why, size: size)
        case .one(let w):
            if size == .medium { medium(w) }
            else { GeometryReader { g in one(w, g.size) }.accessibilityElement(children: .ignore).accessibilityLabel(said(w)) }
        }
    }
    @ViewBuilder private func one(_ w: Glances.Week, _ s: CGSize) -> some View {
        switch size {
        case .disc: GlanceCount(days: w.row)
        case .bar: bar(w, s)
        default: if big { smallBig(w, s) } else { small(w, s) }
        }
    }

    // MARK: Words

    private func unit(_ w: Glances.Week) -> String { Glances.beside(w.row, Glances.inARow(w.row)) }
    /// "days in a row", or "days" where that has no room.
    private func units(_ w: Glances.Week) -> [[String]] { [[unit(w)], [days(w)]] }
    private func days(_ w: Glances.Week) -> String { Glances.beside(w.row, Glances.days(w.row)) }
    private func said(_ w: Glances.Week) -> String {
        Glances.said([Glances.inARow(w.row), Glances.status(w), tr("This week") + (Glances.goal(w).map { Tongue.comma + $0 } ?? ""), w.week.filter(\.out).map { Glances.name($0.day, .wide) }.joined(separator: Tongue.comma)])
    }

    // MARK: Faces

    private func small(_ w: Glances.Week, _ s: CGSize) -> some View {
        GlanceSpots {
            count(w, 58).put(16, 41)
            GlanceFit(names: units(w)) { Text(verbatim: $0).glanceNumber(16, 750).foregroundStyle(ink.ink) }.put(16, 82, room: s.width - 32)
            Text(verbatim: Glances.status(w)).glanceText(12, 540).foregroundStyle(ink.soft).lineLimit(1).minimumScaleFactor(0.8).put(16, 103, room: s.width - 32)
            GlanceMarks(week: w.week, letters: .narrow, size: 12).frame(width: s.width - 32, height: 34).put(16, s.height - 29)
        }
    }
    private func smallBig(_ w: Glances.Week, _ s: CGSize) -> some View {
        GlanceSpots {
            count(w, 60).put(16, 44)
            Text(verbatim: days(w)).glanceNumber(40, 750).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.5).put(16, s.height - 61, room: s.width - 32)
            GlanceMarks(week: w.week, letters: nil, size: 12).frame(width: s.width - 32, height: 34).put(16, s.height - 29)
        }
    }
    private func bar(_ w: Glances.Week, _ s: CGSize) -> some View {
        let x: CGFloat = w.row < 10 ? 30 : w.row < 100 ? 42 : 63
        return GlanceSpots {
            if big {
                count(w, 46).put(0, s.height / 2)
                Text(verbatim: days(w)).glanceText(w.row < 100 ? 34 : 29, 650).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.5).put(w.row < 10 ? 34 : w.row < 100 ? 56 : 84, s.height / 2, room: s.width - (w.row < 100 ? 56 : 84))
            } else {
                count(w, 34).put(0, 20)
                GlanceFit(names: units(w)) { Text(verbatim: $0).glanceNumber(14, 750).foregroundStyle(ink.ink) }.put(x, 12, room: s.width - x)
                Text(verbatim: Glances.status(w)).glanceText(12, 520).foregroundStyle(ink.soft).lineLimit(1).minimumScaleFactor(0.75).put(x, 29, room: s.width - x)
                GlanceMarks(week: w.week, letters: .narrow, size: 12, low: 7).frame(width: s.width, height: 30).put(0, s.height - 15)
            }
        }
    }
    /// The wide one has two places to tap: the week, and the goal.
    private func medium(_ w: Glances.Week) -> some View {
        GeometryReader { g in
            let s = g.size, x: CGFloat = w.row < 10 ? 61 : w.row < 100 ? 84 : 122
            ZStack(alignment: .topTrailing) {
                Group { if big { mediumBig(w, s) } else { mediumWords(w, s, x) } }.accessibilityElement(children: .ignore).accessibilityLabel(said(w))
                if !big {
                    Link(destination: Glances.Link.goal.url) {
                        HStack(spacing: 5) {
                            if w.met { Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(ink.blue).widgetAccentable() }
                            Text(verbatim: Glances.goal(w) ?? tr("Set a goal")).glanceText(14, 570).foregroundStyle(w.goal == nil ? ink.blue : ink.soft).lineLimit(1).minimumScaleFactor(0.7).widgetAccentable(w.goal == nil)
                        }
                        .frame(width: 148, height: 44, alignment: .trailing).padding(.trailing, 16).contentShape(.rect)
                    }
                    .offset(y: s.height - 71 - 22)
                }
            }
        }
    }
    private func mediumWords(_ w: Glances.Week, _ s: CGSize, _ x: CGFloat) -> some View {
        GlanceSpots {
            count(w, 54).put(16, 42)
            GlanceFit(names: units(w)) { Text(verbatim: $0).glanceNumber(19, 750).foregroundStyle(ink.ink) }.put(x, 31, room: s.width - x - 16)
            Text(verbatim: Glances.status(w)).glanceText(14, 520).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.8).put(x, 54, room: s.width - x - 16)
            Text(tr("This week")).glanceNumber(19, 750).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.7).put(16, s.height - 71, room: s.width - 32 - 136)
            GlanceMarks(week: w.week, letters: .abbreviated, size: 14, active: 4, dot: 11).frame(width: s.width - 32, height: 36).put(16, s.height - 30)
        }
    }
    private func mediumBig(_ w: Glances.Week, _ s: CGSize) -> some View {
        GlanceSpots {
            count(w, 60).put(16, 42)
            GlanceFit(names: units(w)) { Text(verbatim: $0).glanceText(40, 600).foregroundStyle(ink.ink) }.put(16, 100, room: s.width - 32)
            GlanceMarks(week: w.week, letters: nil, size: 14, active: 4, dot: 11).frame(width: s.width - 32, height: 36).put(16, s.height - 31)
        }
    }
    private func count(_ w: Glances.Week, _ size: CGFloat) -> some View {
        Text(verbatim: w.row.formatted()).glanceNumber(size).foregroundStyle(way == .stand ? ink.blue : ink.ink).lineLimit(1).fixedSize().widgetAccentable()
    }
}

/// The count alone, for the disc on the Lock Screen.
struct GlanceCount: View {
    var days: Int
    @Environment(\.glanceWay) private var way
    @Environment(\.glanceLook) private var look
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let ink = GlanceInk(look, way), big = type.isAccessibilitySize, long = days > 99
        GeometryReader { g in
            let x = g.size.width / 2, y = g.size.height / 2
            GlanceSpots {
                Text(verbatim: days.formatted()).glanceNumber(big ? (long ? 32 : 42) : long ? 26 : 32).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.6).widgetAccentable().put(x, big ? y : y - 8, .center, room: g.size.width - 10)
                if !big { Text(verbatim: Glances.beside(days, Glances.days(days))).glanceText(12, 600).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.7).put(x, y + 14, .center, room: g.size.width - 18) }
            }
        }
    }
}

/// Seven days: a blue line for one with an outing, a thin one for one without, and a ring for today, filled once somebody was out.
struct GlanceMarks: View {
    var week: [Glances.Week.Spot], letters: Date.FormatStyle.Symbol.Weekday?, size: CGFloat
    /// How thick the line of a day out is, how large the ring, and how far over the foot they stand.
    var active: CGFloat = 3.5, dot: CGFloat = 10, low: CGFloat?
    @Environment(\.glanceWay) private var way
    @Environment(\.glanceLook) private var look

    var body: some View {
        let ink = GlanceInk(look, way), names = letters.map { Glances.names(week.map(\.day), $0) }
        GeometryReader { g in
            let step = g.size.width / 7, wide = (step * 0.7).rounded(), dot = low == nil ? dot : 9
            // The marks stand 21 over the foot of the widget; this row ends 12 over it, or at the foot on the Lock Screen.
            let y = g.size.height - (low ?? 9), up = y - (low == nil ? (size > 13 ? 18 : 16) : 15)
            GlanceSpots {
                ForEach(Array(week.enumerated()), id: \.element.day.number) { j, day in
                    let x = (CGFloat(j) + 0.5) * step
                    if let names {
                        Text(verbatim: names[j]).glanceText(size, day.today ? 750 : day.out ? 610 : 500).foregroundStyle(day.today ? ink.blue : day.out ? ink.ink : ink.soft)
                            .lineLimit(1).minimumScaleFactor(0.7).widgetAccentable(day.today).put(x, up, .center, room: step - 2)
                    }
                    if day.today { today(day.out, wide, dot, ink).put(x, y, .center) }
                    else { Capsule().fill(day.out ? ink.blue : ink.idle).frame(width: wide, height: day.out ? active : 2.5).widgetAccentable(day.out).put(x, y, .center) }
                }
            }
        }
    }
    /// What is left of its line on both sides of the ring, where that is more than a speck.
    private func today(_ out: Bool, _ wide: CGFloat, _ dot: CGFloat, _ ink: GlanceInk) -> some View {
        let stub = (wide - dot - 3) / 2
        return HStack(spacing: 1.5) {
            if stub > 0.9 { Capsule().fill(out ? ink.blue : ink.idle).frame(width: stub, height: out ? active : 2.5).widgetAccentable(out) }
            Group { if out { Circle().fill(ink.blue) } else { Circle().strokeBorder(ink.blue, lineWidth: 2) } }.frame(width: dot, height: dot).widgetAccentable()
            if stub > 0.9 { Capsule().fill(out ? ink.blue : ink.idle).frame(width: stub, height: out ? active : 2.5).widgetAccentable(out) }
        }
    }
}
