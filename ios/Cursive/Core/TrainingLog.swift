import Foundation

// The training log, a month in its weeks, and a week at a glance. All of it is added up from the outings each time and never
// stored, so a deleted outing is gone from it at once. No UI, so it runs on a Mac.

/// What some outings add up to. One of under a minute is a slip of the finger and adds nothing.
struct Totals: Equatable, Sendable {
    var outings = 0
    /// Seconds on the move, metres, and metres climbed where that was measured.
    var moving = 0.0, metres = 0.0, climb = 0.0

    init() {}
    init(_ some: some Sequence<Effort>) {
        for e in some where e.counts { outings += 1; moving += e.moving; metres += e.metres; climb += e.climb }
    }
}

extension Collection where Element == Effort {
    /// What counts until now. A clock that was wrong once can leave an outing in the future: it waits for its day. One from the
    /// far side of the world can carry tomorrow's date, and counts.
    fileprivate func made(_ now: Date, _ calendar: Calendar) -> [Effort] {
        let today = calendar.startOfDay(for: now)
        return filter { $0.counts && calendar.startOfDay(for: $0.start) <= today }
    }
}

// MARK: The log

/// One day of the log: a square, the darker the longer somebody moved.
struct LogDay: Equatable, Sendable, Identifiable {
    /// Its first moment.
    var date: Date
    var sum = Totals()
    /// It is still to come, or not of the year that is shown: nothing to read, and nothing to choose.
    enum State: Sendable { case known, ahead, outside }
    var state = State.known
    var id: Date { date }

    /// Where each of the five steps begins, in minutes on the move. A quarter of an hour and an hour never look the same.
    static let steps = [0.0, 15, 30, 45, 75]
    /// How dark it is: 0 without an outing, then 1 to 5.
    static func step(_ moving: Double) -> Int { moving > 0 ? 1 + (steps.lastIndex { moving >= $0 * 60 } ?? 0) : 0 }
    var step: Int { Self.step(sum.moving) }
}

/// The days of a stretch of time in weeks, from the calendar's own first weekday: each week is a column of the squares.
struct TrainingLog: Equatable, Sendable {
    /// The name of a month, over the column in which it begins.
    struct Month: Equatable, Sendable, Identifiable { var column: Int, date: Date; var id: Int { column } }
    /// Columns of seven days each, the oldest first.
    private(set) var weeks: [[LogDay]] = []
    private(set) var months: [Month] = []
    let today: Date

    /// The last weeks, the running one at the end.
    init(_ all: some Collection<Effort>, weeks count: Int, now: Date, calendar: Calendar) {
        let this = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let first = calendar.date(byAdding: .day, value: -7 * (Swift.max(1, count) - 1), to: this) ?? this
        self.init(all, from: calendar.startOfDay(for: first), count: Swift.max(1, count), only: nil, now, calendar)
    }
    /// The whole year `day` is in. The days of its first and last week that belong to other years are outside.
    init(_ all: some Collection<Effort>, year day: Date, now: Date, calendar: Calendar) {
        if let year = calendar.dateInterval(of: .year, for: day) { self.init(all, over: year, now: now, calendar: calendar) } else { self.init(all, weeks: 53, now: now, calendar: calendar) }
    }
    /// The days of a stretch of time and no others: what else is in its first and its last week is outside.
    init(_ all: some Collection<Effort>, over span: DateInterval, now: Date, calendar: Calendar) {
        let first = calendar.startOfDay(for: calendar.dateInterval(of: .weekOfYear, for: span.start)?.start ?? span.start)
        self.init(all, from: first, count: Swift.max(1, (calendar.days(from: first, to: span.end) + 6) / 7), only: span, now, calendar)
    }
    /// The year `day` is in as three logs of four months each. Under each other they fit on a page, all of the year at once, with
    /// squares large enough for a finger.
    static func thirds(_ all: some Collection<Effort>, year day: Date, now: Date, calendar: Calendar) -> [TrainingLog] {
        guard let year = calendar.dateInterval(of: .year, for: day) else { return [] }
        var months: [DateInterval] = []
        while let next = calendar.dateInterval(of: .month, for: months.last?.end ?? year.start), next.start < year.end, next.end > months.last?.end ?? .distantPast { months.append(next) }
        // Some calendars have thirteen.
        return (0..<3).compactMap { i in
            let mine = months[(i * months.count / 3)..<((i + 1) * months.count / 3)]
            guard let first = mine.first, let last = mine.last else { return nil }
            return TrainingLog(all, over: DateInterval(start: first.start, end: Swift.min(last.end, year.end)), now: now, calendar: calendar)
        }
    }
    private init(_ all: some Collection<Effort>, from first: Date, count: Int, only: DateInterval?, _ now: Date, _ calendar: Calendar) {
        let today = calendar.startOfDay(for: now)
        let sums = Dictionary(grouping: all.made(now, calendar)) { $0.day(calendar) }.mapValues { Totals($0) }
        self.today = today
        for column in 0..<count {
            let week = (0..<7).map { row -> LogDay in
                let date = calendar.startOfDay(for: calendar.date(byAdding: .day, value: column * 7 + row, to: first) ?? first), sum = sums[date] ?? Totals()
                let mine = only.map { $0.start <= date && date < $0.end } ?? true
                return LogDay(date: date, sum: mine ? sum : Totals(), state: !mine ? .outside : date > today && sum.outings == 0 ? .ahead : .known)
            }
            weeks.append(week)
            // Over the last column there is no room for a name.
            if column < count - 1, let begins = week.first(where: { $0.state != .outside && calendar.component(.day, from: $0.date) == 1 }) { months.append(Month(column: column, date: begins.date)) }
        }
        // The log begins in the middle of a month: that one is named too, where its name does not run into the next.
        if let last = weeks.first?.last, (months.first?.column ?? .max) >= Self.room { months.insert(Month(column: 0, date: last.date), at: 0) }
    }
    /// The columns the name of a month takes.
    private static let room = 3

    /// How many outings, how long and how far, over all of it.
    var sum: Totals { weeks.joined().reduce(into: Totals()) { $0.outings += $1.sum.outings; $0.moving += $1.sum.moving; $0.metres += $1.sum.metres; $0.climb += $1.sum.climb } }
    /// Days with an outing.
    var out: Int { weeks.joined().count { $0.sum.outings > 0 } }

    /// Column and row of a day. Nil when it is not in here.
    func place(of date: Date) -> (column: Int, row: Int)? {
        guard let column = weeks.lastIndex(where: { $0[0].date <= date }), let row = weeks[column].firstIndex(where: { $0.date == date }) else { return nil }
        return (column, row)
    }
    func day(_ date: Date) -> LogDay? { place(of: date).map { weeks[$0.column][$0.row] } }

    /// So many days on from one, never into what is still to come or outside.
    func moved(from date: Date, by days: Int) -> LogDay? {
        let all = weeks.flatMap { $0 }
        guard let first = all.firstIndex(where: { $0.state == .known }), let last = all.lastIndex(where: { $0.state == .known }) else { return nil }
        let at = place(of: date).map { $0.column * 7 + $0.row } ?? last
        return all[Swift.min(last, Swift.max(first, at + days))]
    }

    /// The square nearest to a finger, both measured from the corner where the log begins. A finger past the edge means the one at
    /// the edge. Nil on a day that is still to come or outside: what was chosen stays.
    func nearest(x: Double, y: Double, side: Double, gap: Double) -> LogDay? {
        guard !weeks.isEmpty, side + gap > 0 else { return nil }
        func at(_ v: Double, _ count: Int) -> Int { Int(Swift.min(Double(count - 1), Swift.max(0, ((v - side / 2) / (side + gap)).rounded()))) }
        let day = weeks[at(x, weeks.count)][at(y, 7)]
        return day.state == .known ? day : nil
    }

    /// The first day of every year since the first outing, the latest first. This year is always one of them.
    static func years(_ all: some Collection<Effort>, now: Date, calendar: Calendar) -> [Date] { begun(.year, all, now, calendar) }
}

/// The first moment of every year or month from the first outing's to the running one, the latest first.
private func begun(_ unit: Calendar.Component, _ all: some Collection<Effort>, _ now: Date, _ calendar: Calendar) -> [Date] {
    guard var at = calendar.dateInterval(of: unit, for: now)?.start else { return [] }
    let first = all.made(now, calendar).map { $0.day(calendar) }.min() ?? now
    var out = [at]
    while at > first, let before = calendar.dateInterval(of: unit, for: at - 3_600)?.start, before < at { out.append(before); at = before }
    return out
}

// MARK: A month

/// A month in its weeks by the date: the 1st to the 7th, the 8th to the 14th, the 15th to the 21st, the 22nd to the 28th, and
/// whatever days are left. A February of 28 days has four.
struct MonthInWeeks: Equatable, Sendable, Identifiable {
    struct Part: Equatable, Sendable, Identifiable {
        /// Its days of the month.
        var days: ClosedRange<Int>
        /// The first moment of the first and of the last of them.
        var first: Date, last: Date
        var sum = Totals()
        /// Today is one of its days.
        var running = false
        /// It has not begun.
        var ahead = false
        var id: Int { days.lowerBound }
    }
    /// Its first moment.
    let start: Date
    private(set) var parts: [Part] = []
    private(set) var sum = Totals()
    var id: Date { start }

    /// The month `day` is in.
    init(_ all: some Collection<Effort>, month day: Date, now: Date, calendar: Calendar) {
        let today = calendar.startOfDay(for: now), month = calendar.dateInterval(of: .month, for: day)
        start = month?.start ?? calendar.startOfDay(for: day)
        guard let month, let count = calendar.range(of: .day, in: .month, for: day)?.count else { return }
        let mine = all.made(now, calendar).map { (effort: $0, day: $0.day(calendar)) }.filter { month.start <= $0.day && $0.day < month.end }
        sum = Totals(mine.map(\.effort))
        func date(_ d: Int) -> Date { calendar.startOfDay(for: calendar.date(byAdding: .day, value: d - 1, to: month.start) ?? month.start) }
        for from in stride(from: 1, through: count, by: 7) {
            // The last days of a long month are a part of their own, never added to the fourth.
            let to = min(from + 6, count), first = date(from), last = date(to)
            parts.append(Part(days: from...to, first: first, last: last, sum: Totals(mine.filter { first <= $0.day && $0.day <= last }.map(\.effort)),
                              running: first <= today && today <= last, ahead: first > today))
        }
    }

    /// Every month from the first outing's to this one, the latest first.
    static func months(_ all: some Collection<Effort>, now: Date, calendar: Calendar) -> [Date] { begun(.month, all, now, calendar) }
    /// The part to begin with: the running one, else the last with an outing, else the last.
    var chosen: Part? { parts.first(where: \.running) ?? parts.last { $0.sum.outings > 0 } ?? parts.last }
}

// MARK: A week

/// A week at a glance: how often, how long, how far and how high, on how many days, what was wanted, and the week before.
struct Snapshot: Equatable, Sendable, Identifiable {
    /// Its seven days from the calendar's own first weekday, each with its outings.
    let days: [OutDay]
    let sum: Totals
    /// The same of the week before it.
    let before: Totals
    /// It is not over yet.
    let running: Bool
    /// What somebody wants from this week, and what there is of it, in the goal's own unit. Nobody kept what was wanted in an
    /// earlier one, so only the running week has it.
    var goal: Goal?, done = 0.0
    var id: Date { start }
    var start: Date { days.first?.date ?? .distantPast }
    /// The first moment of its last day.
    var end: Date { days.last?.date ?? .distantPast }
    /// Days with an outing.
    var out: Int { days.count { !$0.efforts.isEmpty } }

    /// Whole minutes on the move, as they are shown, more than the week before, or fewer. Nil without a week before to compare it
    /// with, and nil while a running week is still behind: it is not over, and nobody is told off on a Tuesday.
    var more: Int? {
        guard before.outings > 0, sum.outings > 0 else { return nil }
        let minutes = Self.minutes(sum.moving) - Self.minutes(before.moving)
        return running && minutes <= 0 ? nil : minutes
    }
    static func minutes(_ moving: Double) -> Int { Int((moving / 60).rounded()) }

    /// This week, also without an outing, and every earlier one that has one, the latest first.
    static func all(_ all: some Collection<Effort>, goal: Goal?, now: Date, calendar: Calendar) -> [Snapshot] {
        let made = all.made(now, calendar), this = made.week(of: now, calendar)
        guard let start = this.first?.date else { return [] }
        // One made on the far side of the world can already be in next week.
        let earlier = made.weeks(calendar).filter { ($0.first?.date ?? start) < start }
        let sums = Dictionary(([this] + earlier).map { ($0[0].date, Totals($0.flatMap(\.efforts))) }) { a, _ in a }
        return ([this] + earlier).map { days in
            let first = days[0].date, last = calendar.date(byAdding: .day, value: -7, to: first).map { calendar.startOfDay(for: $0) }
            var s = Snapshot(days: days, sum: sums[first] ?? Totals(), before: last.flatMap { sums[$0] } ?? Totals(), running: first == start)
            if s.running, let goal, goal.amount > 0 { s.goal = goal; s.done = goal.done(made, now: now, calendar: calendar) }
            return s
        }
    }
    /// Only the running week.
    static func now(_ all: some Collection<Effort>, goal: Goal?, now: Date, calendar: Calendar) -> Snapshot? {
        // Two weeks are enough, and two clocks can be more than a day apart.
        let near = all.filter { $0.start > now - 18 * 86_400 }
        return self.all(near, goal: goal, now: now, calendar: calendar).first
    }
}
