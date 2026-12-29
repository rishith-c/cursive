import XCTest
@testable import Cursive

/// Days, times and names of plans that went wrong on rare days: a northern June, a clock that changes at midnight, a drive
/// that starts the evening before.
final class PlanCuresTests: XCTestCase {
    private func cal(_ zone: String) -> Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: zone)!; return c }
    private func hours(_ start: Date, low: Double = 0.1) -> [SkyHour] { (0..<48).map { SkyHour(date: start + Double($0) * 3_600, low: low, mid: 0.1, high: 0.1, rain: 0, wind: 2, daylight: true) } }

    /// Last light after midnight belongs to the evening before: the day itself stays open to its end.
    func testANorthernJuneCanBeChosen() {
        let c = cal("America/Anchorage"), start = c.date(from: DateComponents(year: 2027, month: 5, day: 26))!
        let day = SkyDay(start: start, lat: 61.2, lon: -149.9, hours: hours(start), first: start + 43_200, calendar: c)
        XCTAssertNil(SkyDay.civil(on: start, lat: 61.2, lon: -149.9, calendar: c).set)
        XCTAssertEqual(day.span.upperBound, 1_440); XCTAssertLessThan(day.span.lowerBound, 180)
        XCTAssertGreaterThan(Sun.altitude(at: day.date(day.best), lat: 61.2, lon: -149.9), 0)
        let north = cal("Europe/Oslo"), june = north.date(from: DateComponents(year: 2027, month: 6, day: 21))!
        XCTAssertEqual(SkyDay(start: june, lat: 69.6, lon: 18.9, hours: [], calendar: north).span, 0...1_440, "the sun does not set")
        let west = cal("America/Los_Angeles"), usual = west.date(from: DateComponents(year: 2027, month: 6, day: 21))!
        XCTAssertEqual(SkyDay(start: usual, lat: 47.6, lon: -122.3, hours: [], calendar: west).span, 210...1_371)
    }

    /// Made again for the same place and minute it is the same plan; another day is another.
    func testTheSamePlan() {
        let a = PlanStore.fixture()[0]; var b = a; b.id = UUID()
        XCTAssertTrue(PlanStore.kept(for: b, in: [a])?.id == a.id); b.moment += 86_400; XCTAssertNil(PlanStore.kept(for: b, in: [a]))
    }

    func testLeavingTheEveningBeforeSaysItsDay() {
        let c = Calendar.current, moment = c.date(from: DateComponents(year: 2027, month: 1, day: 2, hour: 7, minute: 20))!
        XCTAssertEqual(PlanMath.leaving(moment - 3_600, for: moment, there: .current), AlertPlanner.clock(moment - 3_600, .current))
        XCTAssertEqual(PlanMath.leaving(moment - 8 * 3_600, for: moment, there: .current), BestMornings.brief(moment - 8 * 3_600, now: .now, zone: .current))
        var plan = Plan(placeID: "x", placeName: "X", kind: .peak, lat: 37.9, lon: -122.6, moment: moment, momentName: "Sunrise", zone: TimeZone.current.identifier)
        plan.steps = [.init(time: moment - 8 * 3_600, title: "Leave", detail: "")]
        XCTAssertTrue(plan.message.contains("Leaving Fri"), plan.message)
    }

    /// The clocks in Cairo go from midnight to 1 AM on April 30, 2027. (Covers plans-7 too.)
    func testDaysWhereTheClocksChangeAtMidnight() {
        let c = cal("Africa/Cairo"), friday = c.date(from: DateComponents(year: 2027, month: 4, day: 30, hour: 12))!
        for n in -3...7 { XCTAssertEqual(c.days(from: friday, to: c.date(byAdding: .day, value: n, to: friday)!), n) }
        XCTAssertTrue(BestMornings.when(friday + 64_800, now: friday, zone: c.timeZone, locale: Locale(identifier: "en_US")).hasPrefix("Tomorrow"))
        func out(_ d: Date) -> Effort { Effort(id: UUID(), start: d, end: d + 1_800, moving: 1_800, metres: 3_000) }
        let later = c.date(byAdding: .day, value: 4, to: friday)!
        XCTAssertEqual(Streak([out(friday), out(later)], now: later, calendar: c).days, 1, "three days off end it")
    }

    /// The name of a plan and its verdict come from one rule: high ground alone is not above the clouds.
    func testCloudsBelowOnlyWhereTheVerdictSaysSo() {
        let c = cal("America/Denver"), start = c.date(from: DateComponents(year: 2027, month: 1, day: 20))!, t = start + 11 * 3_600
        let gem = Gem(candidate: Candidate(id: "p", name: "P", kind: .peak, metres: 0, latitude: 39.7, longitude: -105, ele: 2_000))
        func name(_ relief: Double) -> String { PlanMath.name(for: t, gem: gem, sky: SkyCall(chance: .poor, hour: t, reason: "", relief: relief), hours: hours(start, low: 0.9), lat: 39.7, lon: -105, calendar: c) }
        XCTAssertEqual(name(150), "Morning"); XCTAssertEqual(name(700), "Clouds below")
    }

    /// Without a drive the time to get there comes from the distance, also for a saved place, which comes without one.
    func testASavedPlaceFarAwayWithNoDrive() {
        XCTAssertGreaterThan(PlanMath.lead(Legs(away: 200_000), metres: 0), 4 * 3_600)
        XCTAssertEqual(PlanMath.lead(Legs(driveSeconds: 600, away: 200_000), metres: 0), 1_800)
    }

    // In PlanCuresTests.swift; covers N10 too
    /// Kept in another language and in miles, it is read in the reader's own.
    @MainActor func testTheWordsOfAStepAreTheReadersOwn() {
        let gem = Gem(candidate: Candidate(id: "p", name: "East Peak", kind: .peak, metres: 0, latitude: 37.9, longitude: -122.6))
        let legs = Legs(driveSeconds: 2_700, driveMetres: 30_000, walkSeconds: 360, walkMetres: 400, parkingName: "East Peak lot")
        var plan = PlanMath.make(place: gem, wish: Wish(), moment: .now + 86_400, momentName: "Morning", legs: legs, sky: nil, hours: [])
        plan.steps = plan.steps.map { var s = $0; s.detail = "Fremd"; return s }
        let said = Dictionary(uniqueKeysWithValues: plan.steps.map { ($0.title, plan.said($0)) })
        XCTAssertEqual(said["Leave"], "45 min drive, \(Gem.distance(30_000))")
        XCTAssertEqual(said["Arrive"], "Park at East Peak lot")
        XCTAssertEqual(said["Walk"], "\(Say.distance(400)), about 6 min", "the same walk as on the plan page")
        XCTAssertEqual(said["Set up"], "At East Peak, facing the light")
    }
}
