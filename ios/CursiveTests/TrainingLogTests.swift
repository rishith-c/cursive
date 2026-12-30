import XCTest
@testable import Cursive

/// The training log, the months in weeks and the weekly snapshot, from made-up outings and a calendar that never changes.
final class TrainingLogTests: XCTestCase {
    private let calendar = ProgressTests.calendar(firstWeekday: 1)
    private func date(_ y: Int, _ m: Int, _ d: Int, _ hour: Int = 12, _ minute: Int = 0, in c: Calendar? = nil) -> Date {
        (c ?? calendar).date(from: DateComponents(year: y, month: m, day: d, hour: hour, minute: minute))!
    }
    private func out(_ at: Date, minutes: Double = 30, metres: Double = 3000, climb: Double = 0, kind: OutingKind = .run, zone: String? = nil) -> Effort {
        Effort(id: UUID(), start: at, end: at + minutes * 60, kind: kind, moving: minutes * 60, metres: metres, climb: climb, zone: zone.flatMap(TimeZone.init(identifier:)))
    }

    // MARK: The five steps

    func testTheSteps() {
        // A quarter of an hour, half an hour, an ordinary run, an hour and a long one: no two look the same.
        XCTAssertEqual([10, 20, 42, 60, 90].map { LogDay.step($0 * 60) }, [1, 2, 3, 4, 5])
        XCTAssertEqual(LogDay.step(0), 0); XCTAssertEqual(LogDay.step(-5), 0); XCTAssertEqual(LogDay.step(1), 1)
        // By the time itself, never by the minutes shown.
        for (minutes, step) in [(15.0, 2), (30, 3), (45, 4), (75, 5)] {
            XCTAssertEqual(LogDay.step(minutes * 60), step); XCTAssertEqual(LogDay.step(minutes * 60 - 0.1), step - 1)
        }
        XCTAssertEqual(LogDay.steps.count, 5)
    }

    // MARK: The log

    func testTheLastWeeks() {
        // Tuesday, 29 December 2026: the weeks begin on Sunday, and this one on the 27th.
        let now = date(2026, 12, 29, 18), run = out(date(2026, 12, 29, 7), minutes: 24, metres: 3186), walk = out(date(2026, 12, 29, 16), minutes: 18, metres: 1802, kind: .hike)
        let log = TrainingLog([run, walk, out(date(2026, 9, 6)), out(date(2026, 9, 5))], weeks: 17, now: now, calendar: calendar)
        XCTAssertEqual(log.weeks.count, 17); XCTAssertTrue(log.weeks.allSatisfy { $0.count == 7 })
        XCTAssertEqual(log.weeks[0][0].date, date(2026, 9, 6, 0)); XCTAssertEqual(log.weeks[16][0].date, date(2026, 12, 27, 0)); XCTAssertEqual(log.today, date(2026, 12, 29, 0))
        let today = log.day(log.today)
        XCTAssertEqual(today?.sum.outings, 2); XCTAssertEqual(today?.sum.moving, 42 * 60); XCTAssertEqual(today?.sum.metres, 4988); XCTAssertEqual(today?.step, 3)
        XCTAssertEqual(log.sum.outings, 3, "the one of the week before is not in it"); XCTAssertEqual(log.out, 2)
        XCTAssertEqual(log.weeks[16].map(\.state), [.known, .known, .known, .ahead, .ahead, .ahead, .ahead])
        XCTAssertTrue(log.weeks.dropLast().joined().allSatisfy { $0.state == .known })
        // Every day once, and none left out.
        let all = log.weeks.flatMap { $0 }.map(\.date)
        XCTAssertEqual(Set(all).count, 17 * 7); XCTAssertEqual(all, all.sorted())
        XCTAssertTrue(zip(all, all.dropFirst()).allSatisfy { calendar.days(from: $0, to: $1) == 1 })
    }
    func testTheMonthsOverTheLog() {
        let log = TrainingLog([Effort](), weeks: 17, now: date(2026, 12, 29), calendar: calendar)
        // September begins before the first column and has its name there; October in the fourth. January is only just coming.
        XCTAssertEqual(log.months.map(\.column), [0, 3, 8, 12]); XCTAssertEqual(log.months.map { calendar.component(.month, from: $0.date) }, [9, 10, 11, 12])
        // Where the next month begins at once, the end of the last one has no room for its name.
        let close = TrainingLog([Effort](), weeks: 5, now: date(2026, 12, 29), calendar: calendar)
        XCTAssertEqual(close.months.map { calendar.component(.month, from: $0.date) }, [12]); XCTAssertEqual(close.months.map(\.column), [0])
        let tight = TrainingLog([Effort](), weeks: 6, now: date(2026, 12, 29), calendar: calendar)
        XCTAssertEqual(tight.months.map(\.column), [1], "November would run into December")
    }
    func testWeeksBeginWhereThePhoneSays() {
        for (first, day) in [(1, 27), (2, 28), (7, 26)] {
            let c = ProgressTests.calendar(firstWeekday: first), log = TrainingLog([Effort](), weeks: 3, now: date(2026, 12, 29), calendar: c)
            XCTAssertEqual(log.weeks[2][0].date, date(2026, 12, day, 0)); XCTAssertEqual(log.weeks.count, 3)
            XCTAssertEqual(log.place(of: log.today)?.row, 29 - day)
        }
    }
    func testNothingYet() {
        let log = TrainingLog([Effort](), weeks: 17, now: date(2026, 12, 29), calendar: calendar)
        XCTAssertEqual(log.sum, Totals()); XCTAssertEqual(log.out, 0); XCTAssertTrue(log.weeks.joined().allSatisfy { $0.step == 0 })
        XCTAssertEqual(TrainingLog([Effort](), weeks: 0, now: date(2026, 12, 29), calendar: calendar).weeks.count, 1, "never without a week")
    }
    /// Ten to midnight is that day, ten past is the next, and an outing over midnight is of the day it began.
    func testAtMidnight() {
        let late = out(date(2026, 12, 28, 23, 50), minutes: 40), early = out(date(2026, 12, 29, 0, 10), minutes: 10), log = TrainingLog([late, early], weeks: 2, now: date(2026, 12, 29, 0, 30), calendar: calendar)
        XCTAssertEqual(log.day(date(2026, 12, 28, 0))?.sum.moving, 40 * 60); XCTAssertEqual(log.day(date(2026, 12, 29, 0))?.sum.moving, 10 * 60)
        // One second before midnight tomorrow is still to come.
        let before = TrainingLog([late], weeks: 2, now: date(2026, 12, 29, 0) - 1, calendar: calendar)
        XCTAssertEqual(before.day(date(2026, 12, 29, 0))?.state, .ahead); XCTAssertEqual(before.today, date(2026, 12, 28, 0))
    }
    /// Where the clocks go forward at midnight the day begins at one. It is one square like any other, in both directions.
    func testWhereTheClocksChange() {
        for (zone, day) in [("America/Los_Angeles", (2027, 3, 14)), ("America/Los_Angeles", (2027, 11, 7)), ("Africa/Cairo", (2027, 4, 30)), ("Africa/Cairo", (2027, 10, 29)), ("America/Santiago", (2027, 9, 5)), ("Asia/Beirut", (2027, 3, 28)), ("Australia/Lord_Howe", (2027, 10, 3))] {
            let c = ProgressTests.calendar(zone, firstWeekday: 2), morning = date(day.0, day.1, day.2, 9, in: c), all = (-8...8).map { out(c.date(byAdding: .day, value: $0, to: morning)!, minutes: 31) }
            let log = TrainingLog(all, weeks: 4, now: c.date(byAdding: .day, value: 8, to: morning)!, calendar: c), days = log.weeks.flatMap { $0 }
            XCTAssertEqual(log.out, 17, zone); XCTAssertEqual(Set(days.map(\.date)).count, 28, zone)
            XCTAssertEqual(days.filter { $0.sum.outings > 0 }.map(\.sum.outings), Array(repeating: 1, count: 17), zone)
            XCTAssertTrue(days.allSatisfy { $0.date == c.startOfDay(for: $0.date) }, zone)
            XCTAssertEqual(log.moved(from: c.startOfDay(for: morning), by: 1)?.date, c.startOfDay(for: c.date(byAdding: .day, value: 1, to: morning)!), zone)
        }
    }
    /// The date it was where it was made, also when that is tomorrow here. A clock that was wrong does not count ahead.
    func testAnotherZone() {
        let there = ProgressTests.calendar("Pacific/Auckland"), made = out(date(2026, 12, 30, 7, in: there), zone: "Pacific/Auckland"), now = date(2026, 12, 29, 18)
        let log = TrainingLog([made, out(date(2026, 12, 31))], weeks: 2, now: now, calendar: calendar)
        XCTAssertEqual(log.day(date(2026, 12, 30, 0))?.sum.outings, 1); XCTAssertEqual(log.day(date(2026, 12, 30, 0))?.state, .known, "it can be read")
        XCTAssertEqual(log.day(date(2026, 12, 31, 0))?.state, .ahead); XCTAssertEqual(log.day(date(2026, 12, 31, 0))?.sum, Totals())
    }
    func testASlipIsNoOuting() { XCTAssertEqual(TrainingLog([out(date(2026, 12, 29), minutes: 0.9)], weeks: 1, now: date(2026, 12, 29, 13), calendar: calendar).sum, Totals()) }

    // MARK: A year

    func testAWholeYear() {
        for year in 2024...2034 {
            for first in 1...7 {
                let c = ProgressTests.calendar(firstWeekday: first), log = TrainingLog([Effort](), year: date(year, 7, 1), now: date(year, 12, 31, 20), calendar: c), days = log.weeks.flatMap { $0 }
                XCTAssertEqual(days.count { $0.state == .known }, c.range(of: .day, in: .year, for: date(year, 7, 1))!.count, "\(year) \(first)")
                XCTAssertEqual(days.first { $0.state == .known }?.date, date(year, 1, 1, 0)); XCTAssertEqual(days.last { $0.state == .known }?.date, date(year, 12, 31, 0))
                XCTAssertTrue((52...54).contains(log.weeks.count)); XCTAssertEqual(log.months.count, 12); XCTAssertEqual(log.months.first?.column, 0)
                XCTAssertFalse(days.prefix(7).allSatisfy { $0.state == .outside }); XCTAssertFalse(days.suffix(7).allSatisfy { $0.state == .outside })
            }
        }
    }
    func testAYearUnderWay() {
        let all = [out(date(2025, 12, 31)), out(date(2026, 1, 1)), out(date(2026, 3, 3), minutes: 80)], log = TrainingLog(all, year: date(2026, 1, 1), now: date(2026, 3, 4), calendar: calendar)
        XCTAssertEqual(log.sum.outings, 2, "New Year’s Eve is of the old year"); XCTAssertEqual(log.day(date(2025, 12, 31, 0))?.state, .outside)
        XCTAssertEqual(log.day(date(2026, 3, 5, 0))?.state, .ahead); XCTAssertEqual(log.day(date(2026, 3, 3, 0))?.step, 5)
        XCTAssertEqual(TrainingLog.years(all, now: date(2026, 3, 4), calendar: calendar), [date(2026, 1, 1, 0), date(2025, 1, 1, 0)])
        XCTAssertEqual(TrainingLog.years([Effort](), now: date(2026, 3, 4), calendar: calendar), [date(2026, 1, 1, 0)])
    }
    /// The page of a year shows it in three parts: every day is in exactly one of them, and none is so long that its squares get
    /// too small for a finger.
    func testAYearInThreeParts() {
        for (year, first) in [(2023, 1), (2024, 2), (2026, 1), (2026, 7), (2028, 2)] {
            let c = ProgressTests.calendar(firstWeekday: first), all = (1...12).map { out(date(year, $0, 28), minutes: Double($0)) }
            let parts = TrainingLog.thirds(all, year: date(year, 5, 5), now: date(2029, 1, 1), calendar: c), whole = TrainingLog(all, year: date(year, 5, 5), now: date(2029, 1, 1), calendar: c)
            XCTAssertEqual(parts.count, 3); XCTAssertTrue(parts.allSatisfy { (17...19).contains($0.weeks.count) }, "\(year): \(parts.map(\.weeks.count))")
            let days = parts.flatMap { $0.weeks.joined() }.filter { $0.state != .outside }.map(\.date)
            XCTAssertEqual(days, whole.weeks.joined().filter { $0.state != .outside }.map(\.date), "\(year)"); XCTAssertEqual(days.count, year % 4 == 0 ? 366 : 365)
            XCTAssertEqual(parts.map { $0.months.map { c.component(.month, from: $0.date) } }, [[1, 2, 3, 4], [5, 6, 7, 8], [9, 10, 11, 12]])
            XCTAssertEqual(parts.reduce(0) { $0 + $1.sum.moving }, whole.sum.moving); XCTAssertEqual(parts.map(\.sum.outings), [4, 4, 4])
            // A day of another part cannot be chosen here.
            XCTAssertNil(parts[1].nearest(x: 0, y: 0, side: 14, gap: 4).flatMap { c.component(.month, from: $0.date) == 4 ? $0 : nil })
        }
        // Thirteen months in some years of the Hebrew calendar.
        var hebrew = Calendar(identifier: .hebrew); hebrew.timeZone = calendar.timeZone; hebrew.firstWeekday = 1
        let year = hebrew.dateInterval(of: .year, for: date(2026, 12, 29))!, parts = TrainingLog.thirds([Effort](), year: date(2026, 12, 29), now: year.end + 40 * 86_400, calendar: hebrew)
        XCTAssertEqual(parts.flatMap { $0.weeks.joined() }.count { $0.state == .known }, hebrew.days(from: year.start, to: year.end))
    }

    // MARK: Choosing a day

    func testTheNearestSquare() {
        let log = TrainingLog([Effort](), weeks: 17, now: date(2026, 12, 29), calendar: calendar)
        func at(_ x: Double, _ y: Double) -> Date? { log.nearest(x: x, y: y, side: 16, gap: 4)?.date }
        XCTAssertEqual(at(8, 8), date(2026, 9, 6, 0)); XCTAssertEqual(at(17.9, 8), date(2026, 9, 6, 0)); XCTAssertEqual(at(18.1, 8), date(2026, 9, 13, 0)); XCTAssertEqual(at(8, 18.1), date(2026, 9, 7, 0))
        XCTAssertEqual(at(-50, -50), date(2026, 9, 6, 0), "past the edge is the edge"); XCTAssertEqual(at(900, 8), date(2026, 12, 27, 0)); XCTAssertEqual(at(8, 900), date(2026, 9, 12, 0))
        XCTAssertEqual(at(328, 48), date(2026, 12, 29, 0)); XCTAssertNil(at(328, 68), "tomorrow cannot be chosen")
        // In a year the days of another one cannot either: 1 January 2026 was a Thursday.
        let year = TrainingLog([Effort](), year: date(2026, 1, 1), now: date(2026, 12, 29), calendar: calendar)
        XCTAssertNil(year.nearest(x: 8, y: 8, side: 16, gap: 4)); XCTAssertEqual(year.nearest(x: 8, y: 88, side: 16, gap: 4)?.date, date(2026, 1, 1, 0))
    }
    func testDayByDay() {
        let log = TrainingLog([Effort](), weeks: 3, now: date(2026, 12, 29), calendar: calendar)
        XCTAssertEqual(log.moved(from: log.today, by: -1)?.date, date(2026, 12, 28, 0)); XCTAssertEqual(log.moved(from: log.today, by: 1)?.date, log.today, "today is the last")
        XCTAssertEqual(log.moved(from: log.today, by: -7)?.date, date(2026, 12, 22, 0)); XCTAssertEqual(log.moved(from: log.today, by: -400)?.date, date(2026, 12, 13, 0))
        XCTAssertEqual(log.moved(from: date(2020, 1, 1), by: 0)?.date, log.today, "from a day that is not in here, today")
        let year = TrainingLog([Effort](), year: date(2026, 1, 1), now: date(2026, 12, 29), calendar: calendar)
        XCTAssertEqual(year.moved(from: date(2026, 1, 3, 0), by: -30)?.date, date(2026, 1, 1, 0))
    }

    // MARK: A month in its weeks

    private func month(_ y: Int, _ m: Int, _ all: [Effort] = [], now: Date? = nil, _ c: Calendar? = nil) -> MonthInWeeks { MonthInWeeks(all, month: date(y, m, 10), now: now ?? date(2026, 12, 29), calendar: c ?? calendar) }

    func testMonthsOfEveryLength() {
        XCTAssertEqual(month(2026, 12).parts.map(\.days), [1...7, 8...14, 15...21, 22...28, 29...31])
        XCTAssertEqual(month(2026, 11).parts.last?.days, 29...30)
        XCTAssertEqual(month(2024, 2).parts.map(\.days), [1...7, 8...14, 15...21, 22...28, 29...29], "a leap year has a day more")
        XCTAssertEqual(month(2026, 2).parts.map(\.days), [1...7, 8...14, 15...21, 22...28], "and no other a fifth week")
        for m in 1...12 {
            let all = month(2026, m), last = calendar.range(of: .day, in: .month, for: all.start)!.count
            XCTAssertEqual(all.parts.last?.days.upperBound, last); XCTAssertEqual(all.parts.last?.last, date(2026, m, last, 0)); XCTAssertEqual(all.parts.first?.first, date(2026, m, 1, 0)); XCTAssertEqual(all.start, date(2026, m, 1, 0))
            XCTAssertEqual(all.parts.reduce(0) { $0 + $1.days.count }, last)
        }
    }
    func testAMonthAddsUp() {
        let mile = Units.miles.metres
        let all = [(2, 6.2, 137.0), (9, 2.4, 44), (16, 5.6, 112), (20, 5, 100), (23, 10, 182), (29, 1.98, 24), (29, 1.12, 18)].map { out(date(2026, 12, $0.0), minutes: $0.2, metres: $0.1 * mile, climb: 10) }
        let m = month(2026, 12, all + [out(date(2026, 11, 30)), out(date(2027, 1, 1))])
        XCTAssertEqual(m.parts.map { ($0.sum.metres / mile * 10).rounded() / 10 }, [6.2, 2.4, 10.6, 10, 3.1]); XCTAssertEqual(m.parts.map { $0.sum.moving / 60 }, [137, 44, 212, 182, 42])
        XCTAssertEqual(m.parts.map(\.sum.outings), [1, 1, 2, 1, 2]); XCTAssertEqual(m.sum.outings, 7); XCTAssertEqual(m.sum.moving, 617 * 60, accuracy: 0.01); XCTAssertEqual(m.sum.climb, 70)
        XCTAssertEqual(m.parts.map(\.running), [false, false, false, false, true]); XCTAssertEqual(m.chosen?.days, 29...31); XCTAssertFalse(m.parts.contains(where: \.ahead))
    }
    /// The last minute of the 7th and the first of the 8th are in two weeks, in the month the clocks change too.
    func testTheEdgesOfTheWeeks() {
        let all = [out(date(2027, 3, 1, 0)), out(date(2027, 3, 7, 23, 59)), out(date(2027, 3, 8, 0)), out(date(2027, 3, 14, 3)), out(date(2027, 3, 14, 23, 59)), out(date(2027, 3, 31, 23, 59))]
        XCTAssertEqual(month(2027, 3, all, now: date(2027, 3, 31, 23, 59)).parts.map(\.sum.outings), [2, 3, 0, 0, 1])
        let cairo = ProgressTests.calendar("Africa/Cairo", firstWeekday: 7), days = [(29, 23), (30, 1), (30, 23)].map { out(date(2027, 4, $0.0, $0.1, in: cairo)) }
        XCTAssertEqual(MonthInWeeks(days, month: date(2027, 4, 3, in: cairo), now: date(2027, 5, 2, in: cairo), calendar: cairo).parts.map(\.sum.outings), [0, 0, 0, 0, 3])
    }
    func testAMonthUnderWay() {
        let m = month(2026, 12, [out(date(2026, 12, 3))], now: date(2026, 12, 9))
        XCTAssertEqual(m.parts.map(\.ahead), [false, false, true, true, true]); XCTAssertEqual(m.chosen?.days, 8...14)
        XCTAssertEqual(month(2026, 11, [out(date(2026, 11, 3))]).chosen?.days, 1...7, "of a month gone by, the last week with an outing"); XCTAssertEqual(month(2026, 10).chosen?.days, 29...31)
        XCTAssertFalse(month(2026, 11).parts.contains(where: \.running))
    }
    func testEveryMonthSinceTheFirst() {
        let all = [out(date(2026, 1, 31)), out(date(2025, 11, 1, 0))], months = MonthInWeeks.months(all, now: date(2026, 2, 2), calendar: calendar)
        XCTAssertEqual(months, [date(2026, 2, 1, 0), date(2026, 1, 1, 0), date(2025, 12, 1, 0), date(2025, 11, 1, 0)])
        XCTAssertEqual(MonthInWeeks.months([Effort](), now: date(2026, 2, 2), calendar: calendar), [date(2026, 2, 1, 0)])
        // Where the clocks go forward at midnight on the first of a month, that month is not left out.
        let c = ProgressTests.calendar("America/Asuncion"), some = MonthInWeeks.months([out(date(2017, 8, 3, in: c))], now: date(2017, 11, 5, in: c), calendar: c)
        XCTAssertEqual(some.map { c.component(.month, from: $0) }, [11, 10, 9, 8])
    }
    /// Calendars with other months: thirty or twenty-nine days, and the last part is as long as they make it.
    func testOtherCalendars() {
        for name in [Calendar.Identifier.islamicUmmAlQura, .hebrew, .persian, .buddhist, .japanese] {
            var c = Calendar(identifier: name); c.timeZone = calendar.timeZone
            let now = date(2026, 12, 29), m = MonthInWeeks([out(now)], month: now, now: now + 3600, calendar: c), days = c.range(of: .day, in: .month, for: now)!.count
            XCTAssertEqual(m.parts.reduce(0) { $0 + $1.days.count }, days, "\(name)"); XCTAssertEqual(m.sum.outings, 1); XCTAssertEqual(m.parts.count { $0.running && $0.sum.outings == 1 }, 1)
            XCTAssertEqual(TrainingLog([out(now)], year: now, now: now + 3600, calendar: c).sum.outings, 1)
        }
    }

    // MARK: A week at a glance

    private func weeks(_ all: [Effort], goal: Goal? = nil, now: Date) -> [Snapshot] { Snapshot.all(all, goal: goal, now: now, calendar: calendar) }

    func testThisWeek() {
        let now = date(2026, 12, 29, 20)   // Tuesday; the week began on Sunday, the 27th
        let all = [out(date(2026, 12, 27), minutes: 50, metres: 5000, climb: 30), out(date(2026, 12, 29, 7), minutes: 42, metres: 4000), out(date(2026, 12, 29, 17), minutes: 20, metres: 1500, kind: .walk), out(date(2026, 12, 26), minutes: 70, metres: 9000)]
        let s = weeks(all, goal: Goal(amount: 4), now: now)[0]
        XCTAssertEqual(s.sum.outings, 3); XCTAssertEqual(s.sum.moving, 112 * 60); XCTAssertEqual(s.sum.metres, 10_500); XCTAssertEqual(s.sum.climb, 30); XCTAssertEqual(s.out, 2)
        XCTAssertTrue(s.running); XCTAssertEqual(s.start, date(2026, 12, 27, 0)); XCTAssertEqual(s.end, date(2027, 1, 2, 0)); XCTAssertEqual(s.days.count, 7)
        XCTAssertEqual(s.goal?.amount, 4); XCTAssertEqual(s.done, 2, "two outings on a day are one day")
        XCTAssertEqual(s.before.moving, 70 * 60); XCTAssertEqual(s.more, 42)
        XCTAssertEqual(Snapshot.now(all, goal: Goal(amount: 4), now: now, calendar: calendar), s)
    }
    /// A running week is only told when it is ahead; a week that is over is told either way.
    func testTheWeekBefore() {
        let now = date(2026, 12, 29, 20), long = out(date(2026, 12, 22), minutes: 100), short = out(date(2026, 12, 28), minutes: 30), first = out(date(2026, 12, 15), minutes: 120)
        let all = weeks([long, short, first], now: now)
        XCTAssertEqual(all.map(\.start), [date(2026, 12, 27, 0), date(2026, 12, 20, 0), date(2026, 12, 13, 0)])
        XCTAssertNil(all[0].more, "still behind, and not over"); XCTAssertEqual(all[0].before.moving, 6000); XCTAssertEqual(all[1].more, -20); XCTAssertNil(all[2].more, "the first has nothing before it")
        XCTAssertNil(weeks([short, out(date(2026, 12, 13), minutes: 10)], now: now)[0].more, "nor is a week of rest something to beat")
        XCTAssertEqual(weeks([long, first, out(date(2026, 12, 23), minutes: 20)], now: now)[1].more, 0)
        // In whole minutes, as both are shown: 30 and 72 make 42 whatever the seconds were.
        XCTAssertEqual(weeks([out(date(2026, 12, 28), minutes: 72.4), out(date(2026, 12, 21), minutes: 29.6)], now: now)[0].more, 42)
    }
    func testAWeekWithoutAnOuting() {
        let now = date(2026, 12, 29, 20), all = weeks([out(date(2026, 11, 3))], goal: Goal(amount: 3), now: now)
        XCTAssertEqual(all.count, 2, "this week, and the one with an outing"); XCTAssertEqual(all[0].sum, Totals()); XCTAssertEqual(all[0].out, 0); XCTAssertNil(all[0].more)
        XCTAssertEqual(all[0].goal?.amount, 3); XCTAssertNil(all[1].goal, "nobody kept what was wanted then"); XCTAssertFalse(all[1].running)
        XCTAssertEqual(weeks([], now: now).count, 1); XCTAssertNil(weeks([], goal: Goal(amount: 0), now: now)[0].goal)
    }
    /// The goal of a time or a distance is counted in its own unit.
    func testOtherGoals() {
        let now = date(2026, 12, 29, 20), all = [out(date(2026, 12, 28), minutes: 40, metres: 6000), out(date(2026, 12, 27), minutes: 60, metres: 20_000, kind: .ride)]
        XCTAssertEqual(weeks(all, goal: Goal(measure: .time, amount: 9000), now: now)[0].done, 6000); XCTAssertEqual(weeks(all, goal: Goal(measure: .distance, amount: 10_000, kind: .run), now: now)[0].done, 6000)
    }
    /// The week the year ends in is one week, and Saturday night is still in it.
    func testOverTheNewYear() {
        let now = date(2027, 1, 2, 23, 59), all = weeks([out(date(2026, 12, 30)), out(date(2027, 1, 1)), out(date(2027, 1, 2, 23))], now: now)
        XCTAssertEqual(all.count, 1); XCTAssertEqual(all[0].sum.outings, 3); XCTAssertEqual(weeks([out(date(2027, 1, 2, 23))], now: date(2027, 1, 3, 0))[0].sum.outings, 0, "a minute later a new one has begun")
    }
}
