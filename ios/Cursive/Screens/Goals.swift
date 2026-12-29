import SwiftData
import SwiftUI

extension Outing {
    /// Its plain facts, for the goal, the streak and the badges. Never the recording: that is read from disk.
    var effort: Effort {
        Effort(id: id, start: start, end: end, kind: kind, moving: moving, metres: metres, climb: climb ?? 0, placeID: placeID, placeKind: placeKind, reached: reached,
               at: latitude == 0 && longitude == 0 ? nil : Point(lat: latitude, lon: longitude), zone: zone.flatMap(TimeZone.init(identifier:)))
    }
}

/// What the outings on this phone add up to right now. Nothing of it is ever stored.
@MainActor struct Tally {
    let now = Clock.now, all: [Effort], streak: Streak, week: [OutDay], awards: [Award]
    private let outings: [UUID: Outing]

    init(_ some: [Outing], calendar: Calendar = .current) {
        all = some.map(\.effort); outings = Dictionary(some.map { ($0.id, $0) }) { a, _ in a }
        streak = Streak(all, now: now, calendar: calendar); week = all.week(of: now, calendar)
        awards = Badge.awards(all, now: now, calendar: calendar) { Sun.altitude(at: $0, lat: $1.lat, lon: $1.lon) }
    }
    func outing(_ e: Effort) -> Outing? { outings[e.id] }
    func outing(_ id: UUID?) -> Outing? { id.flatMap { outings[$0] } }
}

/// Gives a page the tally of every outing, newest first. It is worked out again when an outing is saved or deleted, at
/// midnight and when the app comes back, and not each time the page is drawn.
struct Tallied<Content: View>: View {
    @Query(Outings.newestFirst) private var outings: [Outing]
    /// Goes up whenever the clock may have moved on.
    @State private var times = 0
    @State private var kept = Kept()
    @ViewBuilder var content: (Tally) -> Content

    @MainActor private final class Kept { var of: (ids: [UUID], times: Int)?, tally: Tally? }
    /// Never one that still holds an outing just deleted: SwiftData stops the app when that is read.
    private var tally: Tally {
        let ids = outings.map(\.id)
        if let t = kept.tally, let of = kept.of, of.ids == ids, of.times == times { return t }
        let t = Tally(outings)
        kept.of = (ids, times); kept.tally = t
        return t
    }
    var body: some View {
        content(tally)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in times += 1 }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in times += 1 }
    }
}

extension Goal {
    /// How many days a week somebody wants to be out, 1 to 7. Nil without a goal.
    static func days(_ kept: Data?) -> Int? { stored(kept).flatMap { $0.measure == .days ? min(7, max(1, Int($0.amount))) : nil } }
}

extension Streak {
    /// The rule in the words it has everywhere (design, C3).
    static var rule: String { tr("Two days off are fine. A third ends it.") }
}

/// This week: its days as small skies, how many of them are wanted, the days in a row, and every month with a day out in it.
struct WeekPage: View {
    @AppStorage(Goal.key) private var stored: Data?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Tallied { t in
            YouPage(title: tr("This week")) {
                week(t).padding(.horizontal, -Spacing.x8).padding(.top, Spacing.x8)
                goal.padding(.vertical, Spacing.x32)
                Hairline()
                streak(t.streak).padding(.vertical, Spacing.x24)
                Hairline()
                months(t).padding(.top, Spacing.x16)
            }
        }
    }

    // MARK: The days and the goal

    private func week(_ t: Tally) -> some View {
        HStack(spacing: 0) {
            ForEach(t.week) { day in
                let some = day.efforts.compactMap(t.outing), today = Calendar.current.isDate(day.date, inSameDayAs: t.now)
                DayLink(date: day.date, outings: some) {
                    VStack(spacing: Spacing.x8) {
                        DayDisc(light: some.first?.light, today: today)
                        Text(day.date.formatted(.dateTime.weekday(.abbreviated))).kitType(.fine, today ? 700 : 500).foregroundStyle(today ? Kit.ink : Kit.soft).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity).contentShape(.rect)
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .contain).accessibilityIdentifier("week")
    }

    /// Fewer and more days a week. Under one there is no goal.
    private var goal: some View {
        let days = Goal.days(stored) ?? 0, words = days == 0 ? tr("No goal") : days == 1 ? tr("1 day a week") : tr("\(days) days a week")
        return HStack(spacing: Spacing.x12) {
            step("minus", tr("Fewer days"), to: days - 1, words).disabled(days == 0).opacity(days == 0 ? 0.35 : 1).accessibilityIdentifier("goalLess")
            Text(words).font(Kit.font("Manrope", 21, 720, .title3)).tracking(-0.75).multilineTextAlignment(.center).contentTransition(.numericText()).frame(maxWidth: .infinity).accessibilityIdentifier("goalDays")
            step("plus", tr("More days"), to: days + 1, words).disabled(days == 7).opacity(days == 7 ? 0.35 : 1).accessibilityIdentifier("goalMore")
        }
    }
    private func step(_ icon: String, _ name: String, to days: Int, _ now: String) -> some View {
        Button {
            withAnimation(still ? nil : .easeOut(duration: 0.18)) { stored = days > 0 ? Goal(amount: Double(days)).stored : nil }
            Haptics.play(days > 0 ? .tick : .click)
        } label: { Image(systemName: icon) }
            .buttonStyle(Circled()).overlay { Circle().strokeBorder(Kit.line).allowsHitTesting(false) }
            .accessibilityLabel(name).accessibilityValue(now)
    }

    // MARK: The days in a row

    private func streak(_ s: Streak) -> some View {
        VStack(spacing: Spacing.x16) {
            (type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Spacing.x12)) : AnyLayout(HStackLayout(spacing: Spacing.x16))) {
                StreakFlame(days: s.days, pale: Kit.track, counts: false).frame(width: 93, height: 93)
                VStack(alignment: type.isAccessibilitySize ? .center : .leading, spacing: 0) {
                    PageTitle(s.days == 1 ? tr("1 day") : tr("\(s.days) days"))
                    if s.best > s.days { Text(tr("Best \(s.best)")).kitType(.text).foregroundStyle(Kit.muted) }
                }
                .monospacedDigit()
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(tr("Day streak")).accessibilityValue(tr("\(s.days), best \(s.best)")).accessibilityIdentifier("streak")
            Text(Streak.rule).kitType(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: The months

    /// This month, and under it every earlier one with a day out in it.
    private func months(_ t: Tally) -> some View {
        let calendar = Calendar.current, days = Dictionary(t.all.weeks(calendar).joined().filter { !$0.efforts.isEmpty }.map { ($0.date, $0.efforts.compactMap(t.outing)) }) { a, _ in a }
        let all = Set((days.keys + [t.now]).compactMap { calendar.dateInterval(of: .month, for: $0)?.start }).sorted(by: >)
        return LazyVStack(alignment: .leading, spacing: Spacing.x24) { ForEach(all, id: \.self) { MonthOut(month: $0, now: t.now, days: days, letters: $0 == all.first) } }
    }
}

/// A month as a calendar: the days out are small round skies, today has a ring.
private struct MonthOut: View {
    /// Its first moment.
    var month: Date, now: Date
    /// The outings of every day out, by its first moment.
    var days: [Date: [Outing]]
    /// The weekdays over it: once is enough.
    var letters: Bool
    /// Their letters in the language chosen, Sunday first.
    private static var weekdays: [String] { var c = Calendar.current; c.locale = Tongue.locale; return c.veryShortStandaloneWeekdaySymbols }

    var body: some View {
        let c = Calendar.current, count = c.range(of: .day, in: .month, for: month)?.count ?? 0, before = (c.component(.weekday, from: month) - c.firstWeekday + 7) % 7
        VStack(alignment: .leading, spacing: Spacing.x8) {
            Text(month.formatted(c.isDate(month, equalTo: now, toGranularity: .year) ? .dateTime.month(.wide) : .dateTime.month(.wide).year())).kitType(.heading, 700).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                if letters {
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { i in Text(Self.weekdays[(i + c.firstWeekday - 1) % 7]).kitType(.fine, 550).foregroundStyle(Kit.muted).frame(maxWidth: .infinity, minHeight: 28) }
                    }
                    .accessibilityHidden(true)
                }
                ForEach(0..<(before + count + 6) / 7, id: \.self) { row in
                    HStack(spacing: 0) { ForEach(0..<7, id: \.self) { i in cell(row * 7 + i - before, of: count, c).frame(maxWidth: .infinity, minHeight: 44) } }
                }
            }
            .padding(.horizontal, -Spacing.x8)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    @ViewBuilder private func cell(_ i: Int, of count: Int, _ c: Calendar) -> some View {
        if (0..<count).contains(i), let day = c.date(byAdding: .day, value: i, to: month) {
            let some = days[c.startOfDay(for: day)] ?? [], today = c.isDate(day, inSameDayAs: now)
            DayLink(date: day, outings: some) {
                Text("\(i + 1)").font(Kit.font("Manrope", 15, 620, .subheadline))
                    .foregroundStyle(!some.isEmpty ? .white : day > now ? Kit.muted : Kit.ink).frame(width: 32, height: 32)
                    .background { if let light = some.first?.light { Circle().fill(light.deep) } }
                    .padding(Spacing.x4).overlay { if today { Circle().strokeBorder(Kit.ink, lineWidth: 2) } }
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
            }
        } else { Color.clear }
    }
}

/// A day that opens what was recorded on it: the outing, or a list when there is more than one. A day without is only read.
private struct DayLink<Label: View>: View {
    var date: Date, outings: [Outing]
    @ViewBuilder var label: Label
    var body: some View {
        if let first = outings.first {
            NavigationLink { if outings.count > 1 { DayPage(date: date) } else { OutingView(outing: first) } } label: { label }
                .buttonStyle(Pressed()).accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
                .accessibilityLabel(Say.day(date)).accessibilityValue(outings.map(Self.words).joined(separator: ", ")).accessibilityIdentifier("day")
        } else { label.accessibilityElement(children: .ignore).accessibilityLabel(Say.day(date)).accessibilityValue(tr("No outing")) }
    }
    /// "Hike, 1.12 mi"; without GPS only its time is known.
    private static func words(_ o: Outing) -> String { o.kind.name + Tongue.comma + (o.metres > 0 ? Say.distance(o.metres) : clock(o.moving)) }
}

/// A day with more than one outing.
struct DayPage: View {
    var date: Date
    @Query(Outings.newestFirst) private var all: [Outing]
    var body: some View { YouPage(title: Say.day(date)) { OutingRows(outings: all.filter { Calendar.current.isDate($0.effort.day(.current), inSameDayAs: date) }, dated: false) } }
}
