import SwiftUI

/// The blues of the training log: one for each of its five steps, from a quarter of an hour to a long day out, and the pale
/// grounds of a day without and of one still to come.
enum LogBlue {
    static let steps = [Color(hex: "#CBE5FF"), Color(hex: "#8FC7FF"), Color(hex: "#4D9DF2"), Kit.accent, Color(hex: "#003D85")]
    static let none = Color(hex: "#E9EFF5"), ahead = Color(hex: "#F6F8FA"), edge = Color(hex: "#E7ECF1")
    static func of(_ step: Int) -> Color { step > 0 ? steps[min(step, steps.count) - 1] : none }
    /// The same step told without a colour: so many thin strokes.
    static func strokes(_ step: Int, in r: CGRect) -> Path {
        let apart = r.width * 0.15, first = r.midX - apart * CGFloat(step - 1) / 2
        return Path { p in for i in 0..<step { p.addRect(CGRect(x: first + apart * CGFloat(i) - 0.6, y: r.midY - r.height * 0.2, width: 1.2, height: r.height * 0.4)) } }
    }
}

/// The training log: a square for every day, a week in each column, the darker the longer somebody moved. A finger on it, or
/// drawn along it, finds the nearest day.
struct LogGrid: View {
    var log: TrainingLog
    @Binding var chosen: Date
    /// So many columns it has room for, where several logs stand under each other with squares of one size.
    var columns: Int?
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let count = max(columns ?? 0, log.weeks.count)
        if type.isAccessibilitySize {
            // Squares as large as a finger. The weeks move to the side, and the letters of the days stay.
            let m = LogMeasure(pitch: 44, side: 40, head: 48)
            HStack(spacing: 0) {
                LogLetters(log: log, measure: m).frame(width: 48, height: m.tall)
                ScrollView(.horizontal, showsIndicators: false) {
                    LogPlot(log: log, chosen: $chosen, measure: m, slides: false).frame(width: m.wide(log.weeks.count), height: m.tall).padding(Spacing.x4)
                }
                .defaultScrollAnchor(UnitPoint(x: CGFloat(log.place(of: chosen)?.column ?? count) / CGFloat(max(1, log.weeks.count - 1)), y: 0))
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        } else {
            AsWideAsTheWeeks(columns: count) {
                LogLetters(log: log, measure: nil)
                LogPlot(log: log, chosen: $chosen, measure: nil, slides: true)
            }
            // Larger, the letters would touch the squares. What the squares say stands under them at every size.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
    }
}

/// Where the squares of a log stand: one every `pitch`, under the names of the months.
struct LogMeasure: Equatable {
    var pitch: CGFloat, side: CGFloat, head: CGFloat
    static let letters: CGFloat = 18
    var gap: CGFloat { pitch - side }
    var tall: CGFloat { head + pitch * 7 - gap }
    func wide(_ columns: Int) -> CGFloat { pitch * CGFloat(columns) - gap }

    init(pitch: CGFloat, side: CGFloat, head: CGFloat) { self.pitch = pitch; self.side = side; self.head = head }
    /// As many columns as fill the width, four fifths of each a square.
    init(columns: Int, in width: CGFloat) { let p = max(1, width / (CGFloat(max(1, columns)) - 0.2)); self.init(pitch: p, side: p * 0.8, head: 24) }
    /// The one a height was made for.
    init(tall: CGFloat) { let p = max(1, (tall - 24) / 6.8); self.init(pitch: p, side: p * 0.8, head: 24) }

    /// From the left edge. The oldest week stands at the beginning of the line: on the right where the language begins there.
    func x(_ column: Int, in width: CGFloat, mirrored: Bool) -> CGFloat { let x = CGFloat(column) * pitch; return mirrored ? width - x - side : x }
}

/// The letters of the days and the squares side by side, exactly as high as the squares become.
private struct AsWideAsTheWeeks: Layout {
    var columns: Int
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let wide = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 354, height: 0)).width
        return CGSize(width: wide, height: LogMeasure(columns: columns, in: wide - LogMeasure.letters).tall)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: b.origin, proposal: ProposedViewSize(width: LogMeasure.letters, height: b.height))
        subviews[1].place(at: CGPoint(x: b.minX + LogMeasure.letters, y: b.minY), proposal: ProposedViewSize(width: b.width - LogMeasure.letters, height: b.height))
    }
}

/// The letters of Monday, Wednesday and Friday beside their rows.
private struct LogLetters: View {
    var log: TrainingLog, measure: LogMeasure?
    @Environment(\.layoutDirection) private var direction
    var body: some View {
        Canvas { ctx, size in
            let m = measure ?? LogMeasure(tall: size.height), c = Calendar.current, right = direction == .rightToLeft
            var said = c; said.locale = Tongue.locale
            for (row, day) in (log.weeks.first ?? []).enumerated() {
                let weekday = c.component(.weekday, from: day.date)
                guard [2, 4, 6].contains(weekday) else { continue }
                let letter = Text(said.veryShortStandaloneWeekdaySymbols[weekday - 1]).font(Kit.style(.fine, 500)).foregroundStyle(Kit.muted)
                ctx.draw(letter, at: CGPoint(x: right ? size.width : 0, y: m.head + m.pitch * CGFloat(row) + m.side / 2), anchor: right ? .trailing : .leading)
            }
        }
        .environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
    }
}

/// The months and the squares, and the finger on them.
private struct LogPlot: View {
    var log: TrainingLog
    @Binding var chosen: Date
    var measure: LogMeasure?
    /// A finger drawn along it goes from day to day. Where the weeks scroll it moves them instead.
    var slides: Bool
    @State private var size = CGSize.zero
    @State private var last = Date.distantPast
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityDifferentiateWithoutColor) private var plain
    /// The ring of the chosen day goes a little past the edge.
    private static let edge = Spacing.x4

    var body: some View {
        let mirrored = direction == .rightToLeft
        Group { if slides { squares(mirrored).gesture(Sideways(on: { pick($0, mirrored) })) } else { squares(mirrored) } }
            // Mirrored by hand: a finger's place is counted from the left in every language.
            .environment(\.layoutDirection, .leftToRight)
    }
    private func squares(_ mirrored: Bool) -> some View {
        Color.clear
            .overlay { Canvas { ctx, size in draw(&ctx, CGSize(width: size.width - Self.edge * 2, height: size.height - Self.edge * 2), mirrored) }.padding(-Spacing.x4) }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .contentShape(.rect).onTapGesture { pick($0, mirrored) }
    }

    private func draw(_ ctx: inout GraphicsContext, _ size: CGSize, _ mirrored: Bool) {
        ctx.translateBy(x: Self.edge, y: Self.edge)
        let m = measure ?? LogMeasure(tall: size.height), round = m.side / 4
        for month in log.months {
            let name = Text(month.date.formatted(.dateTime.month(.abbreviated))).font(Kit.style(.fine, 500)).foregroundStyle(Kit.muted)
            ctx.draw(name, at: CGPoint(x: m.x(month.column, in: size.width, mirrored: mirrored) + (mirrored ? m.side : 0), y: (m.head - 4) / 2), anchor: mirrored ? .trailing : .leading)
        }
        func square(_ column: Int, _ row: Int) -> CGRect { CGRect(x: m.x(column, in: size.width, mirrored: mirrored), y: m.head + m.pitch * CGFloat(row), width: m.side, height: m.side) }
        for (column, week) in log.weeks.enumerated() {
            for (row, day) in week.enumerated() where day.state != .outside {
                let r = square(column, row), shape = Path(roundedRect: r, cornerRadius: round, style: .continuous)
                if day.state == .ahead {
                    ctx.fill(shape, with: .color(LogBlue.ahead))
                    ctx.stroke(Path(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), cornerRadius: round, style: .continuous), with: .color(LogBlue.edge), lineWidth: 1)
                } else {
                    ctx.fill(shape, with: .color(LogBlue.of(day.step)))
                    if plain, day.step > 0 { ctx.fill(LogBlue.strokes(day.step, in: r), with: .color(day.step > 3 ? .white : Kit.ink)) }
                }
            }
        }
        if let at = log.place(of: chosen), log.weeks[at.column][at.row].state == .known {
            let r = square(at.column, at.row)
            ctx.stroke(Path(roundedRect: r.insetBy(dx: -0.75, dy: -0.75), cornerRadius: round + 0.75, style: .continuous), with: .color(Kit.paper), lineWidth: 1.5)
            ctx.stroke(Path(roundedRect: r.insetBy(dx: -1.75, dy: -1.75), cornerRadius: round + 1.75, style: .continuous), with: .color(Kit.ink), lineWidth: 1.5)
        }
    }

    private func pick(_ p: CGPoint, _ mirrored: Bool) {
        let m = measure ?? LogMeasure(tall: size.height), x = mirrored ? size.width - p.x : p.x
        guard let day = log.nearest(x: x, y: p.y - m.head, side: m.side, gap: m.gap), day.date != chosen else { return }
        chosen = day.date
        // Not twice in the same moment under a quick finger.
        if Date.now.timeIntervalSince(last) > 0.06 { Haptics.play(.tick); last = .now }
    }
}

/// From less to more in the five blues, and what is measured.
struct LogLegend: View {
    @Environment(\.accessibilityDifferentiateWithoutColor) private var plain
    var body: some View {
        HStack(spacing: Spacing.x4) {
            Text(tr("Moving time"))
            Spacer(minLength: Spacing.x8)
            Text(tr("Less"))
            ForEach(1...5, id: \.self) { step in
                RoundedRectangle(cornerRadius: 3, style: .continuous).fill(LogBlue.of(step)).frame(width: 12, height: 12)
                    .overlay { if plain { GeometryReader { g in LogBlue.strokes(step, in: CGRect(origin: .zero, size: g.size)).fill(step > 3 ? .white : Kit.ink) } } }
            }
            Text(tr("More"))
        }
        .kitType(.fine).foregroundStyle(Kit.muted).lineLimit(1).minimumScaleFactor(0.7).dynamicTypeSize(...DynamicTypeSize.xxxLarge).accessibilityHidden(true)
    }
}

/// The chosen day and what was done on it: "Tue, Dec 29", "42 min · 3.1 mi".
struct LogReading: View {
    var day: LogDay, now: Date
    /// It leads to that day.
    var leads = false
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let large = type.isAccessibilitySize, out = day.sum.outings > 0
        (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x4)) : AnyLayout(HStackLayout(spacing: Spacing.x8))) {
            Text(Say.date(day.date, now: now)).kitType(.secondary, 650).foregroundStyle(Kit.ink)
            if !large { Spacer(minLength: 0) }
            HStack(spacing: Spacing.x8) {
                if out { Text(Say.done(day.sum)).figures(.secondary).foregroundStyle(Kit.ink) } else { Text(tr("No outing")).kitType(.secondary).foregroundStyle(Kit.muted) }
                if leads, out { Image(systemName: "chevron.forward").font(.system(size: 12, weight: .semibold)).foregroundStyle(Kit.icon) }
            }
        }
        .lineLimit(large ? nil : 1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect)
    }
}

extension View {
    /// A training log to be heard as one thing: the chosen day, a day on or back with a flick, a week by an action.
    func logHeard(_ log: TrainingLog, _ chosen: Binding<Date>) -> some View {
        let day = log.day(chosen.wrappedValue)
        func move(_ days: Int) { if let to = log.moved(from: chosen.wrappedValue, by: days) { chosen.wrappedValue = to.date } }
        return accessibilityElement(children: .ignore).accessibilityLabel(tr("Training log"))
            .accessibilityValue(day.map { $0.date.formatted(.dateTime.weekday(.wide).month(.wide).day().year()) + ". " + Say.heard($0.sum) } ?? "")
            .accessibilityAdjustableAction { move($0 == .increment ? 1 : -1) }
            .accessibilityAction(named: tr("Next week")) { move(7) }.accessibilityAction(named: tr("Previous week")) { move(-7) }
            .accessibilityIdentifier("log")
    }
}
