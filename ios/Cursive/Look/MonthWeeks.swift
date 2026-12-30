import SwiftUI

/// A month in its weeks, by the date as it stands on a calendar: the 1st to the 7th, the 8th to the 14th, and so on. How far or
/// how long each was, side by side, and what the touched one came to. The arrows lead to every month since the first outing.
struct MonthWeeks: View {
    /// Every outing there is.
    var all: [Effort], now: Date
    /// Told which week is chosen, at first and each time it is another one.
    var shown: (MonthInWeeks.Part?) -> Void = { _ in }
    /// Nil is the month that is running, and the week it runs in.
    @State private var month: Date?
    @State private var chosen: Int?
    @State private var by = By.far
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still

    enum By: CaseIterable { case far, long
        var name: String { switch self { case .far: tr("Distance"); case .long: tr("Moving time") } }
        func value(_ t: Totals) -> Double { switch self { case .far: t.metres; case .long: t.moving } }
        @MainActor func words(_ t: Totals) -> String { switch self { case .far: Say.far(t.metres); case .long: Say.long(t.moving) } }
        /// What the highest bar stands for at least, so that a quiet month does not look like a full one: the next four miles, five
        /// kilometres or hour above the longest week.
        @MainActor func top(_ all: [Totals]) -> Double {
            let step = self == .long ? 3_600 : Say.units == .miles ? 4 * Units.miles.metres : 5_000
            return max(1, ((all.map(value).max() ?? 0) / step).rounded(.up)) * step
        }
    }

    var body: some View {
        let c = Calendar.current, months = MonthInWeeks.months(all, now: now, calendar: c), at = month.flatMap { m in months.firstIndex { c.isDate($0, inSameDayAs: m) } } ?? 0
        let m = MonthInWeeks(all, month: months.isEmpty ? now : months[at], now: now, calendar: c), one = m.parts.first { $0.id == chosen } ?? m.chosen
        VStack(alignment: .leading, spacing: 0) {
            Turner(name: m.start.formatted(.dateTime.month(.wide).year()), before: at + 1 < months.count ? { turn(to: months[at + 1]) } : nil, after: at > 0 ? { turn(to: months[at - 1]) } : nil)
            total(m).padding(.top, Spacing.x4)
            Words(all: By.allCases, chosen: $by) { $0.name }.padding(.top, Spacing.x12)
            if type.isAccessibilitySize { lines(m, one).padding(.top, Spacing.x16) } else {
                bars(m, one).padding(.top, Spacing.x16)
                if let one { reading(one) }
            }
        }
        .animation(still ? nil : .easeOut(duration: 0.25), value: by)
        .onChange(of: one, initial: true) { shown($1) }
        .accessibilityElement(children: .contain).accessibilityIdentifier("weeks")
    }

    /// How far or how long the whole month was, and how often somebody was out.
    private func total(_ m: MonthInWeeks) -> some View {
        let large = type.isAccessibilitySize
        return (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.x12))) {
            Text(by.words(m.sum)).kitType(.title).monospacedDigit().contentTransition(.numericText())
            Text(Say.outings(m.sum.outings)).kitType(.secondary, 500).foregroundStyle(Kit.soft)
        }
        .foregroundStyle(Kit.ink).accessibilityElement(children: .combine).accessibilityIdentifier("monthTotal")
    }

    // MARK: Side by side

    private static let tall: CGFloat = 76
    private func bars(_ m: MonthInWeeks, _ one: MonthInWeeks.Part?) -> some View {
        let top = by.top(m.parts.map(\.sum)), empty = m.sum.outings == 0
        return HStack(alignment: .top, spacing: Spacing.x4) {
            ForEach(m.parts) { part in
                Button { touch(part) } label: { bar(part, of: top, on: part.id == one?.id, first: part.id == m.parts.first?.id, low: empty) }
                    .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(Say.span(part.first, part.last)).accessibilityValue(heard(part))
                    .accessibilityAddTraits(part.id == one?.id ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("weekBar")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
    private func bar(_ p: MonthInWeeks.Part, of top: Double, on: Bool, first: Bool, low: Bool) -> some View {
        let value = by.value(p.sum), color = on ? Kit.accent : LogBlue.of(2)
        return VStack(spacing: Spacing.x8) {
            VStack(spacing: Spacing.x4) {
                if value > 0 { Text(by.words(p.sum)).font(Kit.font("Manrope", 13, on ? 700 : 600, .footnote)).monospacedDigit().foregroundStyle(on ? Kit.accent : Kit.muted).lineLimit(1).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true) }
                UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8, style: .continuous).fill(value > 0 ? color : on ? Kit.accent : Kit.ink.opacity(0.16))
                    .frame(width: 32, height: value > 0 ? max(4, Self.tall * value / top) : 2)
            }
            .frame(height: low ? 24 : Self.tall + 24, alignment: .bottom).frame(maxWidth: .infinity)
            .overlay(alignment: .bottom) { Hairline() }
            VStack(spacing: Spacing.x4) {
                Text(first ? Say.span(p.first, p.last) : p.days.count == 1 ? "\(p.days.lowerBound)" : "\(p.days.lowerBound)–\(p.days.upperBound)").kitType(.fine, on ? 650 : 500).foregroundStyle(on ? Kit.accent : Kit.muted).lineLimit(1).minimumScaleFactor(0.7)
                Circle().fill(p.running ? Kit.accent : .clear).frame(width: 4, height: 4)
            }
        }
        .contentShape(.rect)
    }

    /// What the touched week came to.
    private func reading(_ p: MonthInWeeks.Part) -> some View {
        HStack(spacing: Spacing.x8) {
            Text(named(p)).kitType(.secondary, 550)
            Spacer(minLength: 0)
            if p.sum.outings > 0 { Text(Say.done(p.sum)).figures(.secondary) } else { Text(p.ahead ? "" : tr("No outing")).kitType(.secondary).foregroundStyle(Kit.muted) }
        }
        .foregroundStyle(Kit.ink).lineLimit(1).minimumScaleFactor(0.8).frame(minHeight: 44).padding(.top, Spacing.x4)
        .accessibilityElement(children: .combine).accessibilityIdentifier("weekReading")
    }
    /// "Dec 29 – 31 · This week".
    private func named(_ p: MonthInWeeks.Part) -> String { Say.span(p.first, p.last) + (p.running ? " · " + tr("This week") : "") }
    private func heard(_ p: MonthInWeeks.Part) -> String { [p.running ? tr("This week") : nil, Say.heard(p.sum), p.sum.outings > 1 ? Say.outings(p.sum.outings) : nil].compactMap { $0 }.joined(separator: Tongue.comma) }

    // MARK: One under the other

    /// At the largest text sizes each week is a line of its own.
    private func lines(_ m: MonthInWeeks, _ one: MonthInWeeks.Part?) -> some View {
        let top = by.top(m.parts.map(\.sum))
        return VStack(alignment: .leading, spacing: Spacing.x24) {
            ForEach(m.parts) { p in
                Button { touch(p) } label: {
                    VStack(alignment: .leading, spacing: Spacing.x4) {
                        Text(named(p)).kitType(.secondary, 550).foregroundStyle(Kit.muted)
                        Text(p.sum.outings > 0 ? by.words(p.sum) : tr("No outing")).figures().foregroundStyle(Kit.ink)
                        if p.sum.outings > 0 { FarLine(part: by.value(p.sum) / top) }
                    }
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(Say.span(p.first, p.last)).accessibilityValue(heard(p))
                .accessibilityAddTraits(p.id == one?.id ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("weekBar")
            }
        }
    }

    private func turn(to m: Date) { withAnimation(still ? nil : .easeOut(duration: 0.25)) { month = m; chosen = nil } }
    private func touch(_ p: MonthInWeeks.Part) {
        guard p.id != chosen else { return }
        withAnimation(still ? nil : .easeOut(duration: 0.18)) { chosen = p.id }
        Haptics.play(.tick)
    }
}
