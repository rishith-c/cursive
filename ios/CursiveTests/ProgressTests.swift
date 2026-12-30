import XCTest
@testable import Cursive

/// The streak and the goal, from made-up days. The calendar is fixed, so the machine's own zone changes nothing.
final class ProgressTests: XCTestCase {
    static func calendar(_ zone: String = "America/Los_Angeles", firstWeekday: Int = 2) -> Calendar {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: zone)!; c.firstWeekday = firstWeekday; return c
    }
    let calendar = calendar()
    /// Noon on a day of March 2027; the 14th is when the clocks go forward in Los Angeles.
    private func day(_ d: Int, hour: Int = 12, minute: Int = 0) -> Date { calendar.date(from: DateComponents(year: 2027, month: 3, day: d, hour: hour, minute: minute))! }
    private func out(_ at: Date, minutes: Double = 30, metres: Double = 3000, kind: OutingKind = .run) -> Effort {
        Effort(id: UUID(), start: at, end: at + minutes * 60, kind: kind, moving: minutes * 60, metres: metres)
    }
    private func streak(_ days: [Int], today: Int) -> Streak { Streak(days.map { out(day($0)) }, now: day(today, hour: 18), calendar: calendar) }

    func testEachDayAddsOne() {
        XCTAssertEqual(streak([1, 2, 3], today: 3).days, 3)
        XCTAssertTrue(streak([1, 2, 3], today: 3).today)
        XCTAssertEqual(streak([], today: 3).days, 0); XCTAssertNil(streak([], today: 3).until)
        // Twice in one day is one day.
        XCTAssertEqual(streak([3, 3, 3], today: 3).days, 1)
    }
    /// Two days off in a row keep it, a third ends it, and rest adds nothing.
    func testRest() {
        XCTAssertEqual(streak([1, 4], today: 4).days, 2)
        XCTAssertEqual(streak([1, 5], today: 5).days, 1)
        XCTAssertEqual(streak([1, 2], today: 4).days, 2)
        // The third day after is still open: it ends only once that day has passed.
        let open = streak([1, 2], today: 5)
        XCTAssertEqual(open.days, 2); XCTAssertFalse(open.today); XCTAssertEqual(open.until, calendar.startOfDay(for: day(5)))
        XCTAssertEqual(streak([1, 2], today: 6).days, 0)
    }
    func testTheBestStays() {
        let s = streak([1, 2, 3, 4, 10, 11], today: 11)
        XCTAssertEqual(s.days, 2); XCTAssertEqual(s.best, 4)
        XCTAssertEqual(streak([1, 2, 3, 4], today: 20).best, 4)
    }
    /// The night the clocks change is 23 hours long, and still one day.
    func testAcrossTheChangeOfTheClocks() { XCTAssertEqual(streak([12, 13, 14, 15, 16], today: 16).days, 5) }

    func testAnOutingOverMidnightIsOfTheDayItBegan() {
        let late = out(day(2, hour: 23, minute: 50), minutes: 100)
        XCTAssertEqual([late].days(calendar), [calendar.startOfDay(for: day(2))])
        XCTAssertEqual(Streak([late], now: day(3, hour: 8), calendar: calendar).days, 1)
        XCTAssertFalse(Streak([late], now: day(3, hour: 8), calendar: calendar).today)
    }
    /// A slip of the finger is no day, and a wrong clock does not count ahead.
    func testWhatDoesNotCount() {
        XCTAssertEqual(Streak([out(day(3), minutes: 0.9)], now: day(3, hour: 18), calendar: calendar).days, 0)
        XCTAssertEqual(Streak([out(day(3), minutes: 1)], now: day(3, hour: 18), calendar: calendar).days, 1)
        XCTAssertEqual(streak([9], today: 3).days, 0)
    }

    /// Seven days from the first weekday of the phone, each with its outings, the longest first.
    func testAWeekDayByDay() {
        let long = out(day(3, hour: 17), minutes: 50), short = out(day(3, hour: 7), minutes: 20), slip = out(day(4), minutes: 0.5), next = out(day(8))
        let week = [short, long, slip, next].week(of: day(5), calendar)
        XCTAssertEqual(week.map(\.date), (1...7).map { calendar.startOfDay(for: day($0)) })
        XCTAssertEqual(week.map { $0.efforts.map(\.id) }, [[], [], [long.id, short.id], [], [], [], []])
        XCTAssertEqual([next].week(of: day(5), Self.calendar(firstWeekday: 1)).first?.date, calendar.startOfDay(for: day(0)), "where weeks begin on Sunday this one began on 28 February")
        // The week the clocks change is seven days too, and an evening after it still belongs to its own day.
        let late = out(day(14, hour: 23, minute: 30))
        XCTAssertEqual([late].week(of: day(10), calendar).map { $0.efforts.count }, [0, 0, 0, 0, 0, 0, 1])
        XCTAssertEqual(Set([late].week(of: day(16), calendar).map(\.date)).count, 7)
    }
    /// Only weeks with an outing, the latest first; a hundred on one day stay one day.
    func testWeeks() {
        let all = [out(day(1)), out(day(24)), out(day(3))] + (0..<100).map { out(day(25, hour: 6, minute: $0), minutes: 2) }, weeks = all.weeks(calendar)
        XCTAssertEqual(weeks.map { $0[0].date }, [calendar.startOfDay(for: day(22)), calendar.startOfDay(for: day(1))])
        XCTAssertEqual(weeks[0].map { $0.efforts.count }, [0, 0, 1, 100, 0, 0, 0]); XCTAssertEqual([Effort]().weeks(calendar).count, 0)
    }

    func testAGoalOfDays() {
        // 1 March 2027 is a Monday.
        let all = [out(day(1)), out(day(1, hour: 17)), out(day(3)), out(day(7)), out(day(8))], goal = Goal(measure: .days, amount: 3)
        XCTAssertEqual(goal.done(all, now: day(7), calendar: calendar), 3); XCTAssertTrue(goal.met(all, now: day(7), calendar: calendar))
        XCTAssertEqual(goal.done(all, now: day(8), calendar: calendar), 1, "a new week starts from nothing")
        // Where the week begins on Sunday, the 7th belongs to the next one.
        XCTAssertEqual(goal.done(all, now: day(5), calendar: Self.calendar(firstWeekday: 1)), 2)
    }
    func testAGoalOfTimeAndDistance() {
        let all = [out(day(1), minutes: 40, metres: 6000), out(day(2), minutes: 60, metres: 25_000, kind: .ride), out(day(3), minutes: 5, metres: 700)]
        XCTAssertEqual(Goal(measure: .time, amount: 9000).done(all, now: day(4), calendar: calendar), 105 * 60, accuracy: 0.1)
        XCTAssertEqual(Goal(measure: .distance, amount: 10_000, kind: .run).done(all, now: day(4), calendar: calendar), 6700, accuracy: 0.1, "a ride is no run")
        XCTAssertFalse(Goal(measure: .days, amount: 0).met(all, now: day(4), calendar: calendar))
    }
    func testAGoalIsKept() {
        let g = Goal(measure: .distance, amount: 16_093.44, kind: .run)
        XCTAssertEqual(Goal.stored(g.stored), g); XCTAssertNil(Goal.stored(nil)); XCTAssertNil(Goal.stored(Data("?".utf8)))
    }

    // into ProgressTests (CursiveTests/ProgressTests.swift)
    /// Monday evening and Tuesday morning in Tokyo stay two days once the phone is home in Los Angeles, also before Tuesday has begun there.
    func testADayIsTheOneOfWhereItWas() throws {
        let tokyo = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo")), there = Self.calendar("Asia/Tokyo")
        func made(_ d: Int, _ hour: Int) -> Effort {
            let at = there.date(from: DateComponents(year: 2027, month: 3, day: d, hour: hour))!
            return Effort(id: UUID(), start: at, end: at + 1_800, moving: 1_800, metres: 3_000, zone: tokyo)
        }
        let c = Self.calendar(), all = [made(8, 19), made(9, 7)]
        func first(_ d: Int) -> Date { c.date(from: DateComponents(year: 2027, month: 3, day: d))! }
        XCTAssertEqual(all.days(c), [first(8), first(9)])
        for now in [first(8) + 21 * 3_600, first(10)] {
            XCTAssertEqual(all.week(of: now, c).map { $0.efforts.count }, [1, 1, 0, 0, 0, 0, 0])
            XCTAssertEqual(Goal().done(all, now: now, calendar: c), 2); XCTAssertEqual(Streak(all, now: now, calendar: c).days, 2)
        }
        XCTAssertTrue(Streak(all, now: first(8) + 21 * 3_600, calendar: c).today)
        // Monday morning there is still Sunday here: the goal and the week count it in the same week.
        XCTAssertEqual(Goal().done([made(8, 7)], now: first(10), calendar: c), 1)
        XCTAssertEqual([made(8, 7)].week(of: first(10), c).map { $0.efforts.count }, [1, 0, 0, 0, 0, 0, 0])
    }
}

/// Every badge's rule, from made-up outings: what earns it, what does not, and how far it is until then.
final class BadgeTests: XCTestCase {
    private let calendar = ProgressTests.calendar()
    private let peak = Point(lat: 37.929, lon: -122.577)
    private func at(_ d: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date { calendar.date(from: DateComponents(year: 2027, month: 3, day: d, hour: hour, minute: minute))! }
    private func out(_ start: Date, _ kind: OutingKind = .run, metres: Double = 3000, minutes: Double = 30, climb: Double = 0, place: String = "", reached: Bool = true, somewhere: Bool = true) -> Effort {
        Effort(id: UUID(), start: start, end: start + minutes * 60, kind: kind, moving: minutes * 60, metres: metres, climb: climb,
               placeID: place, placeKind: place.isEmpty ? "" : "peak", reached: reached && !place.isEmpty, at: somewhere ? peak : nil)
    }
    /// Up from seven to seven, everywhere: the rules are tried here, not the sun.
    private func sun(_ d: Date, _: Point) -> Double { let h = d.timeIntervalSince(calendar.startOfDay(for: d)) / 3600; return -0.833 + 50 * sin((h - 7) / 12 * .pi) }
    private func awards(_ all: [Effort], now: Date? = nil) -> [Award] { Badge.awards(all, now: now ?? at(31, 23), calendar: calendar, sun: sun) }
    private func award(_ b: Badge, _ all: [Effort], now: Date? = nil) -> Award { awards(all, now: now).first { $0.badge == b }! }
    private func earned(_ b: Badge, _ all: [Effort]) -> UUID? { award(b, all).earned?.outing }

    func testNothingYet() {
        let all = awards([])
        XCTAssertEqual(all.map(\.badge), Badge.allCases); XCTAssertEqual(all.count, 15)
        XCTAssertTrue(all.allSatisfy { $0.earned == nil && $0.amount == 0 && $0.progress == nil }); XCTAssertEqual(all.latest, [])
    }
    func testFirstTracksNeedARoute() {
        let bare = out(at(1), metres: 0, somewhere: false), slip = out(at(2), metres: 40, minutes: 0.5), first = out(at(3)), second = out(at(4))
        XCTAssertNil(earned(.firstTracks, [bare, slip])); XCTAssertEqual(earned(.firstTracks, [bare, slip, first, second]), first.id)
    }
    func testDistancesInOneOuting() {
        XCTAssertNil(earned(.oneMile, [out(at(1), .run, metres: 1700), out(at(1), .ride, metres: 9000), out(at(2), .walk, metres: 1500)]))
        for kind in [OutingKind.walk, .hike] { let o = out(at(1), kind, metres: 1610); XCTAssertEqual(earned(.oneMile, [o]), o.id) }
        // Two shorter runs do not add up to one, and a ride or a walk is no run.
        XCTAssertNil(earned(.fiveK, [out(at(1)), out(at(2)), out(at(3), .ride, metres: 6000), out(at(4), .walk, metres: 6000)]))
        let five = out(at(5), metres: 5200), ten = out(at(6), metres: 10_050), ride = out(at(7), .ride, metres: 16_100)
        XCTAssertEqual(earned(.fiveK, [five, ten]), five.id); XCTAssertEqual(earned(.fiveK, [ten]), ten.id, "ten holds five")
        XCTAssertEqual(earned(.tenK, [five, ten]), ten.id); XCTAssertEqual(earned(.tenOnWheels, [five, ten, ride]), ride.id)
        XCTAssertNil(earned(.tenOnWheels, [out(at(1), .run, metres: 17_000)]))
    }
    /// What its own summary calls 5.00 km is five kilometres here too.
    func testAsTheSummarySaysIt() {
        XCTAssertNotNil(earned(.fiveK, [out(at(1), metres: 4996)])); XCTAssertNil(earned(.fiveK, [out(at(1), metres: 4994)]))
        XCTAssertNotNil(earned(.highGround, [out(at(1), climb: 304.7)])); XCTAssertNil(earned(.highGround, [out(at(1), climb: 304.6)]))
        XCTAssertNotNil(earned(.hourOut, [out(at(1), minutes: 59.995)])); XCTAssertNil(earned(.hourOut, [out(at(1), minutes: 59.98)]))
    }
    /// Five kilometres in under 25 minutes, wherever in a run they are, and only in a run.
    func testOnFire() throws {
        func run(_ d: Int, _ seconds: Double, _ kind: OutingKind = .run) -> Effort { var e = out(at(d), kind, metres: 8000, minutes: 45); e.bests = Bests(); e.bests?[.km5] = .init(seconds: seconds, end: 1900); return e }
        let slow = run(1, 1600), nearly = run(2, 1499.6), ride = run(3, 700, .ride), fast = run(4, 1499.4), faster = run(5, 1300)
        XCTAssertNil(earned(.onFire, [slow, nearly, ride]), "25:00 is not under 25 minutes, and a ride is no run")
        let e = try XCTUnwrap(award(.onFire, [slow, nearly, fast, faster]).earned)
        XCTAssertEqual(e.outing, fast.id); XCTAssertEqual(e.moment, .moving(1900), "when it was done, not when the run ended")
        XCTAssertEqual(award(.onFire, [slow, ride]).progress, "Fastest so far: 26:40"); XCTAssertEqual(award(.onFire, [slow, nearly]).progress, "Fastest so far: 25:00")
        XCTAssertLessThan(award(.onFire, [nearly]).amount, Badge.onFire.target, "its line is not full")
        // A run nobody has looked through yet, and a short one.
        XCTAssertNil(award(.onFire, [out(at(1), metres: 6000), run(2, 0.4, .walk)]).progress); XCTAssertNil(award(.onFire, []).progress)
    }
    func testHighGroundAndAnHour() {
        let hill = out(at(1), .hike, climb: 210), high = out(at(2), .ride, climb: 320), long = out(at(3), .walk, metres: 0, minutes: 61, somewhere: false)
        XCTAssertNil(earned(.highGround, [hill, hill])); XCTAssertEqual(earned(.highGround, [hill, high]), high.id)
        XCTAssertEqual(earned(.hourOut, [hill, high, long]), long.id, "time alone is enough")
        // Standing about is not moving.
        var pause = out(at(4), minutes: 40); pause.end += 3600
        XCTAssertNil(earned(.hourOut, [pause]))
    }
    func testFirstAndLastLight() throws {
        let early = out(at(1, 6, 50)), day = out(at(2, 9)), late = out(at(3, 18, 40)), night = out(at(4, 21))
        XCTAssertNil(earned(.firstLight, [day, late, night])); XCTAssertNil(earned(.lastLight, [early, day, night]))
        let up = try XCTUnwrap(award(.firstLight, [early, day]).earned), down = try XCTUnwrap(award(.lastLight, [early, late]).earned)
        XCTAssertEqual(up.outing, early.id); XCTAssertEqual(up.date.timeIntervalSince(at(1, 7)), 0, accuracy: 2)
        XCTAssertEqual(down.outing, late.id); XCTAssertEqual(down.date.timeIntervalSince(at(3, 19)), 0, accuracy: 2)
        // Out all night: both, each at its own minute. And nobody knows the sun of an outing without a place.
        let through = out(at(5, 18), minutes: 14 * 60)
        XCTAssertEqual(earned(.firstLight, [through]), through.id); XCTAssertEqual(earned(.lastLight, [through]), through.id)
        XCTAssertNil(earned(.firstLight, [out(at(1, 6, 50), somewhere: false)]))
    }
    /// With the real sun, at the minute the rest of the app says it comes up.
    func testTheRealSun() throws {
        let hike = out(at(1, 6, 10), .hike, minutes: 90, place: "peak")
        let e = try XCTUnwrap(Badge.awards([hike], now: at(2), calendar: calendar) { Sun.altitude(at: $0, lat: $1.lat, lon: $1.lon) }.first { $0.badge == .firstLight }?.earned)
        XCTAssertEqual(e.date.timeIntervalSince(try XCTUnwrap(Sun.rise(on: at(1), lat: peak.lat, lon: peak.lon, calendar: calendar))), 0, accuracy: 2)
    }
    func testPlaces() {
        let four = (1...4).map { out(at($0), place: "p\($0)") }, missed = out(at(5), place: "p5", reached: false), again = out(at(6), place: "p1"), fifth = out(at(7), place: "p5")
        XCTAssertNil(earned(.fivePlaces, four + [missed, again])); XCTAssertEqual(award(.fivePlaces, four + [missed, again]).progress, "4 of 5 places")
        XCTAssertEqual(earned(.fivePlaces, four + [missed, again, fifth]), fifth.id)
        // Twice in one day is one date, and nowhere is no place.
        XCTAssertNil(earned(.backAgain, [out(at(1, 8), place: "p"), out(at(1, 17), place: "p"), out(at(2)), out(at(3))]))
        XCTAssertEqual(earned(.backAgain, four + [missed, again]), again.id); XCTAssertEqual(award(.backAgain, four).progress, "1 of 2 dates")
    }
    func testAllFour() {
        let run = out(at(1)), ride = out(at(2), .ride), walk = out(at(3), .walk), hike = out(at(4), .hike)
        XCTAssertEqual(award(.allFour, [run, ride, run, walk]).progress, "3 of 4 sports"); XCTAssertEqual(earned(.allFour, [run, ride, walk, hike]), hike.id)
    }
    /// The seventh day of a run with rest in it, and only days in a row.
    func testSevenDays() {
        let kept = [1, 2, 4, 7, 8, 9, 12, 13].map { out(at($0)) }
        XCTAssertEqual(earned(.sevenDays, kept), kept[6].id)
        let broken = [1, 2, 3, 4, 8, 9, 10].map { out(at($0)) }
        XCTAssertNil(earned(.sevenDays, broken))
        XCTAssertEqual(award(.sevenDays, broken, now: at(11)).progress, "3 of 7 days", "as the streak says it")
        XCTAssertNil(award(.sevenDays, broken, now: at(20)).progress, "one that ended is no part of the next")
        XCTAssertNotNil(award(.sevenDays, kept, now: at(30)).earned, "and what was earned stays")
    }
    func testAHundredMiles() throws {
        let mile = Units.miles.metres, all = (1...11).map { out(at($0), .ride, metres: mile * 9.5, minutes: 60) }
        XCTAssertEqual(award(.hundredMiles, Array(all.prefix(10))).progress, "95 of 100 mi")
        let e = try XCTUnwrap(award(.hundredMiles, all).earned)
        XCTAssertEqual(e.outing, all[10].id)
        // Five of its nine and a half miles were missing.
        guard case .metres(let m) = e.moment else { return XCTFail("\(e.moment)") }
        XCTAssertEqual(m, 5 * mile, accuracy: 0.1); XCTAssertEqual(e.date.timeIntervalSince(all[10].start), 3600 * 5 / 9.5, accuracy: 1)
    }
    /// The oldest outing that did it has it, in whatever order they come; one found later that is older takes it over.
    func testTheFirstOneHasIt() {
        let all = [out(at(3), metres: 5100), out(at(1), metres: 5300), out(at(2), metres: 5200)], older = out(at(1, 7, 30), metres: 6000)
        XCTAssertEqual(earned(.fiveK, all), all[1].id); XCTAssertEqual(awards(all), awards(all.reversed()))
        XCTAssertEqual(earned(.fiveK, all + [older]), older.id)
        XCTAssertNil(award(.fiveK, all, now: at(1, 9) - 86_400).earned, "a wrong clock does not earn ahead")
    }
    /// Nothing is kept: without its outing a badge goes to the next one that did it, or is still to earn.
    func testDeleting() {
        var all = [out(at(1), metres: 5100), out(at(2), metres: 7000), out(at(3), metres: 2100)]
        XCTAssertEqual(earned(.fiveK, all), all[0].id)
        all.removeFirst(); XCTAssertEqual(earned(.fiveK, all), all[0].id)
        all.removeFirst(); XCTAssertNil(earned(.fiveK, all)); XCTAssertEqual(award(.fiveK, all).progress, "2.1 of 5 km")
    }
    func testAHundredOutingsOnOneDay() {
        let all = (0..<100).map { out(at(6, 5, $0 * 8), OutingKind.allCases[$0 % 4], metres: 2000, minutes: 7, place: "p\($0 % 6)") }
        let got = awards(all, now: at(6, 23))
        XCTAssertEqual(got.count, 15)
        XCTAssertEqual(got.first { $0.badge == .sevenDays }?.amount, 1); XCTAssertNil(got.first { $0.badge == .backAgain }?.earned)
        XCTAssertEqual(got.first { $0.badge == .firstTracks }?.earned?.outing, all[0].id); XCTAssertEqual(got.first { $0.badge == .allFour }?.earned?.outing, all[3].id)
        XCTAssertEqual(got.first { $0.badge == .fivePlaces }?.earned?.outing, all[4].id); XCTAssertEqual(got.first { $0.badge == .hundredMiles }?.earned?.outing, all[80].id)
        // One order for all that came on the same day: the latest minute first.
        XCTAssertEqual(got.latest.map { $0.earned!.date }, got.latest.map { $0.earned!.date }.sorted(by: >))
    }
    func testHowFarItIs() {
        let all = [out(at(1), metres: 4980, minutes: 28, climb: 189), out(at(2), .walk, metres: 900)]
        XCTAssertEqual(award(.fiveK, all).progress, "4.9 of 5 km", "never the target while it is not done"); XCTAssertEqual(award(.tenK, all).progress, "4.9 of 10 km")
        XCTAssertEqual(award(.highGround, all).progress, "620 of 1,000 ft"); XCTAssertEqual(award(.hourOut, all).progress, "30 of 60 min")
        XCTAssertEqual(award(.oneMile, all).progress, "0.5 of 1 mi"); XCTAssertNil(award(.tenOnWheels, all).progress)
        XCTAssertNil(award(.firstLight, all).progress); XCTAssertNil(award(.firstTracks, all).progress, "an earned one has a date instead")
    }

    func testTheVeryMinute() {
        // A minute of standing after 1000 m, then faster.
        let samples = (0...40).map { i -> Sample in
            let n = Double(i), after = Double(max(0, i - 10))
            return Sample(t: n * 30, d: n * 100 + after * 50, climb: n * 10, point: peak.moved(east: n * 100 - 3000, north: 0), at: n * 30 + (i > 10 ? 60 : 0))
        }
        let run = Run(start: at(1), mode: "run", name: "", samples: samples)
        func minute(_ m: Award.Moment) -> Double { run.date(of: .init(outing: run.id, date: at(1), moment: m, at: peak)).timeIntervalSince(at(1)) }
        XCTAssertEqual(minute(.metres(1000)), 300); XCTAssertEqual(minute(.metres(1001)), 390, "after the pause"); XCTAssertEqual(minute(.climb(200)), 660)
        XCTAssertEqual(minute(.moving(600)), 660); XCTAssertEqual(minute(.arrival), 28 * 30 + 60); XCTAssertEqual(minute(.finish), 1260); XCTAssertEqual(minute(.sun), 0)
    }

    /// What someone has had for years is not announced; what an outing earns is shown once.
    func testShownOnce() throws {
        let store = try XCTUnwrap(UserDefaults(suiteName: "badge-test")); store.removePersistentDomain(forName: "badge-test")
        let old = out(at(1), metres: 5100), new = out(at(2), .hike, metres: 1700)
        XCTAssertEqual(Badge.fresh(awards([old, new]), from: new.id, in: store).map(\.badge), [.oneMile])
        XCTAssertEqual(Badge.fresh(awards([old, new]), from: new.id, in: store).map(\.badge), [.oneMile], "until it was shown")
        Badge.seen(Badge.fresh(awards([old, new]), from: new.id, in: store), in: store)
        XCTAssertEqual(Badge.fresh(awards([old, new]), from: new.id, in: store), []); XCTAssertEqual(Badge.fresh(awards([old, new]), from: old.id, in: store), [])
        // Somebody's very first outing has something to show too.
        store.removePersistentDomain(forName: "badge-test")
        XCTAssertEqual(Badge.fresh(awards([old]), from: old.id, in: store).map(\.badge), [.firstTracks, .fiveK])
        store.removePersistentDomain(forName: "badge-test")
    }
    func testWords() {
        for b in Badge.allCases { XCTAssertFalse(b.name.isEmpty); XCTAssertTrue(b.rule.todo.hasSuffix(".") && b.rule.done.hasPrefix("You ")); XCTAssertGreaterThan(b.target, 0) }
        XCTAssertEqual(Set(Badge.allCases.map(\.name)).count, 15)
    }
}
