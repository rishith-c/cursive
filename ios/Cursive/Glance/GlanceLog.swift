import SwiftUI
import WidgetKit

/// The training log: a square for every day, the darker the longer somebody was out, a week in each column and this one at the
/// end. The days in a row stand over it, or beside it on the wide one, which also names the months.
struct GlanceLog: View {
    var face: Glances.WeekFace, size: Glances.Size
    @Environment(\.glanceWay) private var way
    @Environment(\.glanceLook) private var look
    @Environment(\.dynamicTypeSize) private var type

    private var ink: GlanceInk { GlanceInk(look, way) }
    private var big: Bool { type.isAccessibilitySize }

    var body: some View {
        switch face {
        case .blank(let why): GlanceBlank(kind: .log, why: why, size: size)
        case .one(let w): GeometryReader { g in one(w, g.size) }.accessibilityElement(children: .ignore).accessibilityLabel(said(w))
        }
    }
    @ViewBuilder private func one(_ w: Glances.Week, _ s: CGSize) -> some View {
        switch size {
        case .disc: disc(w, s)
        case .medium: medium(w, s)
        default: small(w, s)
        }
    }
    private func said(_ w: Glances.Week) -> String { Glances.said([size == .disc ? nil : tr("Training log"), Glances.inARow(w.row), Glances.status(w)]) }
    private func days(_ w: Glances.Week) -> String { Glances.beside(w.row, Glances.days(w.row)) }
    private func units(_ w: Glances.Week) -> [[String]] { [[Glances.beside(w.row, Glances.inARow(w.row))], [days(w)]] }
    private func count(_ w: Glances.Week, _ size: CGFloat) -> some View {
        Text(verbatim: w.row.formatted()).glanceNumber(size).foregroundStyle(way == .stand ? ink.blue : ink.ink).lineLimit(1).fixedSize().widgetAccentable()
    }

    /// Ten weeks. The count and its words share one line.
    private func small(_ w: Glances.Week, _ s: CGSize) -> some View {
        let side = (s.width - 32 - 9 * 3) / 10, high = side * 7 + 18
        return GlanceSpots {
            HStack(alignment: .center, spacing: 6) {
                count(w, big ? 42 : 34)
                GlanceFit(names: units(w)) { Text(verbatim: $0).glanceNumber(big ? 24 : 14, 750).foregroundStyle(ink.ink) }.offset(y: big ? 5.5 : 6.5)
            }
            .put(16, (s.height - 16 - high) / 2 + (big ? 3 : 5), room: s.width - 32)
            GlanceSquares(weeks: Array(w.log.suffix(10)), side: side, gap: 3).put(16, s.height - 16 - high / 2)
        }
    }
    /// Twelve weeks, a quarter of a year, with the names of its months.
    private func medium(_ w: Glances.Week, _ s: CGSize) -> some View {
        let gap: CGFloat = 3, side = (s.height - 34 - 16 - 6 * gap) / 7, step = side + gap, weeks = Array(w.log.suffix(12)), wide = step * 12 - gap, x = s.width - 16 - wide, y = s.height / 2
        return GlanceSpots {
            count(w, 54).put(16, big ? y - 20 : y - 25)
            GlanceFit(names: units(w)) { Text(verbatim: $0).glanceNumber(big ? 28 : 16, 750).foregroundStyle(ink.ink) }.put(16, big ? y + 26 : y + 15, room: x - 24)
            if !big { Text(verbatim: Glances.status(w)).glanceText(12, 540).foregroundStyle(ink.soft).lineLimit(1).minimumScaleFactor(0.75).put(16, y + 36, room: x - 28) }
            GlanceSquares(weeks: weeks, side: side, gap: gap).put(x, s.height - 16 - (side * 7 + 6 * gap) / 2)
            if !big { ForEach(Self.months(weeks), id: \.column) { m in Text(verbatim: m.name).glanceText(12, 540).foregroundStyle(ink.soft).lineLimit(1).fixedSize().put(x + CGFloat(m.column) * step, 23) } }
        }
    }
    /// Over the column a month begins in; the one the log starts in is named where its name does not run into the next. The last
    /// column has no room for one.
    static func months(_ weeks: [[Glances.Week.Spot]]) -> [(column: Int, name: String)] {
        var out = weeks.enumerated().compactMap { j, week in j < weeks.count - 1 ? week.first { $0.day.number % 100 == 1 }.map { (column: j, name: Glances.month($0.day)) } : nil }
        if let last = weeks.first?.last, (out.first?.column ?? .max) >= 3 { out.insert((0, Glances.month(last.day)), at: 0) }
        return out
    }

    /// The count in a ring of this week: a piece for each day, bright once somebody was out.
    private func disc(_ w: Glances.Week, _ s: CGSize) -> some View {
        let whole = min(s.width, s.height) - 6
        return ZStack {
            ForEach(Array(w.week.enumerated()), id: \.element.day.number) { j, day in
                Arc(at: Double(j) / 7, part: 0.112).stroke(day.out ? ink.blue : ink.idle, style: StrokeStyle(lineWidth: 4, lineCap: .round)).frame(width: whole, height: whole).widgetAccentable(day.out)
            }
            VStack(spacing: -3) {
                Text(verbatim: w.row.formatted()).glanceNumber(w.row > 99 ? 22 : big ? 32 : 27).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.6).widgetAccentable()
                if !big { Text(verbatim: days(w)).glanceText(10, 600).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.7) }
            }
            .frame(width: whole - 16)
        }
        .frame(width: s.width, height: s.height)
    }
    /// A piece of a ring, its middle so much of the way round from the top.
    private struct Arc: Shape {
        var at: Double, part: Double
        func path(in r: CGRect) -> Path {
            Path { $0.addArc(center: CGPoint(x: r.midX, y: r.midY), radius: min(r.width, r.height) / 2 - 2, startAngle: .degrees((at - part / 2) * 360 - 90), endAngle: .degrees((at + part / 2) * 360 - 90), clockwise: false) }
        }
    }
}

/// The squares themselves. Today without an outing is a ring, as in the week; the days to come are left out.
struct GlanceSquares: View {
    var weeks: [[Glances.Week.Spot]], side: CGFloat, gap: CGFloat
    @Environment(\.glanceWay) private var way
    @Environment(\.glanceLook) private var look
    var body: some View {
        let ink = GlanceInk(look, way), corner = side * 0.25
        HStack(alignment: .top, spacing: gap) {
            ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                VStack(spacing: gap) {
                    ForEach(week, id: \.day.number) { day in
                        Group {
                            if day.ahead { Color.clear }
                            else if day.today, !day.out { RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(ink.blue, lineWidth: 1.5).widgetAccentable() }
                            else { RoundedRectangle(cornerRadius: corner, style: .continuous).fill(ink.steps[min(5, max(0, day.step))]).widgetAccentable(day.out) }
                        }
                        .frame(width: side, height: side)
                    }
                }
            }
        }
        .fixedSize()
    }
}
