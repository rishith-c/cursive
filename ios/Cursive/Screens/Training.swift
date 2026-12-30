import SwiftUI

extension Tally {
    /// The last weeks as squares: seventeen are four months, as wide as a phone.
    var log: TrainingLog { TrainingLog(all, weeks: 17, now: now, calendar: .current) }
    func snapshot(_ goal: Goal?) -> Snapshot? { Snapshot.now(all, goal: goal, now: now, calendar: .current) }
    /// The outings of these days, both of them included, the latest first.
    func outings(_ first: Date, _ last: Date) -> [Outing] { all.filter { let d = $0.day(.current); return first <= d && d <= last }.compactMap(outing) }
}

/// All of the training on the You page: this week, the days in a row, the log, the month in its weeks and the latest records.
/// Each part stands by itself and can be used alone.
struct TrainingParts: View {
    var tally: Tally
    @AppStorage(Goal.key) private var stored: Data?
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let week = tally.snapshot(Goal.stored(stored)) { SnapshotCard(week: week) }
            NavigationLink { WeekPage() } label: { StreakSign(streak: tally.streak, leads: true) }.buttonStyle(Pressed()).padding(.top, Spacing.x24)
            LogPart(log: tally.log, now: tally.now).padding(.top, Spacing.x24)
            MonthWeeks(all: tally.all, now: tally.now).padding(.top, Spacing.x32)
            RecordsPart(records: tally.records, now: tally.now, outing: tally.outing).padding(.top, Spacing.x16)
        }
    }
}

// MARK: The log

/// The training log of the last months, and the way to the whole year.
struct LogPart: View {
    var log: TrainingLog, now: Date
    /// Nil is today.
    @State private var chosen: Date?
    var body: some View {
        let day = chosen.flatMap(log.day) ?? log.day(log.today), at = Binding { day?.date ?? log.today } set: { chosen = $0 }
        VStack(alignment: .leading, spacing: 0) {
            PartLink(title: tr("Training log"), more: tr("Year")) { LogPage() }.accessibilityIdentifier("logYear")
            LogGrid(log: log, chosen: at).logHeard(log, at).padding(.top, Spacing.x8)
            if let day { LogDayLine(day: day, now: now).padding(.top, Spacing.x4) }
            LogLegend()
        }
    }
}

/// The chosen day in a line. One with an outing leads to it.
private struct LogDayLine: View {
    var day: LogDay, now: Date
    var body: some View {
        if day.sum.outings > 0 {
            NavigationLink { DayOuting(date: day.date) } label: { LogReading(day: day, now: now, leads: true) }.buttonStyle(Pressed()).accessibilityElement(children: .combine).accessibilityIdentifier("logDay")
        } else { LogReading(day: day, now: now).accessibilityElement(children: .combine).accessibilityIdentifier("logDay") }
    }
}

/// What was recorded on a day: the outing itself, or a list where there is more than one.
private struct DayOuting: View {
    var date: Date
    var body: some View {
        Tallied { t in
            let some = t.outings(date, date)
            if some.count == 1 { OutingView(outing: some[0]) } else { DayPage(date: date) }
        }
    }
}

/// The training log of a whole year on one page, in three parts of four months. A finger drawn along them finds a day, and the
/// day leads to its outing. The arrows lead to the years before.
struct LogPage: View {
    /// The first day of the year that is shown. Nil is this one.
    @State private var year: Date?
    var body: some View {
        Tallied { t in
            let c = Calendar.current, years = TrainingLog.years(t.all, now: t.now, calendar: c), at = year.flatMap { years.firstIndex(of: $0) } ?? 0, shown = years.isEmpty ? t.now : years[at]
            PaperPage(title: tr("Training log")) {
                Turner(name: shown.formatted(.dateTime.year()), before: at + 1 < years.count ? { year = years[at + 1] } : nil, after: at > 0 ? { year = years[at - 1] } : nil)
                LogYear(whole: TrainingLog(t.all, year: shown, now: t.now, calendar: c), parts: TrainingLog.thirds(t.all, year: shown, now: t.now, calendar: c), now: t.now).id(shown)
            }
        }
    }
}

private struct LogYear: View {
    var whole: TrainingLog, parts: [TrainingLog], now: Date
    /// Nil is today, or the last day out of a year that is over.
    @State private var chosen: Date?
    private var day: LogDay? {
        if let day = (chosen ?? whole.today).day(in: whole) { return day }
        let known = whole.weeks.joined().filter { $0.state == .known }
        return known.last { $0.sum.outings > 0 } ?? known.last
    }
    var body: some View {
        let day = day, at = Binding { day?.date ?? whole.today } set: { chosen = $0 }, columns = parts.map(\.weeks.count).max()
        VStack(alignment: .leading, spacing: 0) {
            Text(Say.outings(whole.sum.outings) + (whole.sum.outings > 0 ? " · " + Say.done(whole.sum) : "")).kitType(.secondary).monospacedDigit().foregroundStyle(Kit.soft)
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("yearTotal")
            // Over the squares, where the finger does not hide it.
            if let day {
                HStack(spacing: 0) {
                    LogDayLine(day: day, now: now).padding(.trailing, Spacing.x8)
                    step("chevron.backward", tr("Previous day"), -1, day)
                    step("chevron.forward", tr("Next day"), 1, day).padding(.trailing, -Spacing.x12)
                }
                .padding(.top, Spacing.x16)
            }
            VStack(alignment: .leading, spacing: Spacing.x16) { ForEach(parts.indices, id: \.self) { i in LogGrid(log: parts[i], chosen: at, columns: columns) } }
                .logHeard(whole, at).padding(.top, Spacing.x8)
            LogLegend().padding(.top, Spacing.x16)
        }
    }
    private func step(_ icon: String, _ name: String, _ days: Int, _ day: LogDay) -> some View {
        let to = whole.moved(from: day.date, by: days).flatMap { $0.date == day.date ? nil : $0.date }
        return Sign(icon, name) { if let to { chosen = to; Haptics.play(.tick) } }.disabled(to == nil).opacity(to == nil ? 0.3 : 1)
    }
}
private extension Date {
    /// This day of a log, where it can be chosen.
    func day(in log: TrainingLog) -> LogDay? { log.day(self).flatMap { $0.state == .known ? $0 : nil } }
}

// MARK: The month

/// A month in its weeks, and what was recorded in the chosen one.
struct WeeksPage: View {
    @State private var part: MonthInWeeks.Part?
    var body: some View {
        Tallied { t in
            PaperPage(title: tr("Month")) {
                MonthWeeks(all: t.all, now: t.now) { part = $0 }
                if let part { OutingRows(outings: t.outings(part.first, part.last)).padding(.top, Spacing.x8) }
            }
        }
    }
}

#if DEBUG
/// `-tab You -screen log`, `weeks`, `snapshot` and `records`, best with `-outing year`: a year of made-up outings. `lastweek` is the
/// snapshot of the week before.
struct TrainingPage: View {
    var name: String
    static let names = ["log", "weeks", "snapshot", "lastweek", "records"]
    var body: some View {
        switch name {
        case "log": LogPage()
        case "weeks": WeeksPage()
        case "records": RecordsPage()
        case "lastweek": SnapshotPage(start: Calendar.current.dateInterval(of: .weekOfYear, for: Clock.now).flatMap { Calendar.current.date(byAdding: .day, value: -7, to: $0.start) })
        default: SnapshotPage()
        }
    }
}
#endif
