import XCTest
@testable import Cursive
import CoreLocation

/// Best mornings' ranking: pure, so the clock, the zone and the sky are all made up here.
final class BestMorningsTests: XCTestCase {
    private let la = TimeZone(identifier: "America/Los_Angeles")!
    private let tokyo = TimeZone(identifier: "Asia/Tokyo")!

    private func cal(_ zone: TimeZone) -> Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = zone; return c }
    /// 4 pm on 4 January 2027, on that clock.
    private func now(_ zone: TimeZone) -> Date { cal(zone).date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 16))! }

    private func gem(_ name: String, lat: Double = 37.93, lon: Double = -122.58, ele: Double? = 100, kind: Kind = .view, metres: Double = 1_000) -> Gem {
        Gem(candidate: Candidate(id: name, name: name, kind: kind, metres: metres, latitude: lat, longitude: lon, ele: ele))
    }

    typealias Cover = (Double, Double, Double)
    private let poor: Cover = (0.5, 0.95, 0.9), colour: Cover = (0.05, 0.6, 0.3), clear: Cover = (0.05, 0.05, 0.1), fog: Cover = (0.9, 0.05, 0.1)

    /// `days` of hourly sky from today's midnight; `good` gives a day its cover.
    private func hours(_ zone: TimeZone, lat: Double = 37.93, lon: Double = -122.58, days: Int = 10, rain: Double = 0, _ good: (Int, Int) -> Cover?) -> [SkyHour] {
        let c = cal(zone), today = c.startOfDay(for: now(zone))
        return (0..<days * 24).map { n in
            let date = c.date(byAdding: .hour, value: n, to: today)!, s = good(n / 24, n % 24) ?? poor
            return SkyHour(date: date, low: s.0, mid: s.1, high: s.2, rain: rain, wind: 3, daylight: Sun.altitude(at: date + 1800, lat: lat, lon: lon) > -3)
        }
    }

    private func rank(_ places: [Gem], _ forecasts: [String: [SkyHour]], _ zone: TimeZone? = nil, ground: Double? = 0) -> BestMornings.Ranked? {
        let z = zone ?? la
        return BestMornings.rank(places: places, forecasts: forecasts, now: now(z), zone: z, ground: ground)
    }

    func testTheRarerSightFirstThenColourThenClear() {
        let places = [gem("Clear"), gem("Colour"), gem("Fog", ele: 800, kind: .peak)]
        let out = rank(places, ["Clear": hours(la) { d, _ in d == 1 ? self.clear : nil }, "Colour": hours(la) { d, _ in d == 2 ? self.colour : nil },
                                "Fog": hours(la) { d, h in d == 3 && (4...10).contains(h) ? self.fog : nil }])!
        XCTAssertEqual(out.list.map(\.gem.name), ["Fog", "Colour", "Clear"])
        XCTAssertEqual(out.list.map(\.reason).prefix(2), ["Clear above, fog below", "Some cloud to catch the light"])
        XCTAssertTrue(out.list[2].reason.hasPrefix("Clear sky at sun"), out.list[2].reason)
        XCTAssertFalse(out.poor); XCTAssertEqual(out.days, 10)
    }

    func testOnePerPlaceTwoPerDayAndSevenAtMost() {
        let places = (0..<12).map { gem("P\($0)", metres: Double($0) * 100) }
        // Every place clear every day.
        let all = rank(places, Dictionary(uniqueKeysWithValues: places.map { ($0.id, hours(la) { _, _ in self.clear }) }))!.list
        XCTAssertEqual(all.count, BestMornings.most)
        XCTAssertEqual(Set(all.map(\.gem.id)).count, all.count)
        let days = Dictionary(grouping: all) { cal(la).startOfDay(for: $0.date) }
        XCTAssertLessThanOrEqual(days.values.map(\.count).max()!, 2)
    }

    func testSunriseIsNotSunset() {
        let morning = rank([gem("A")], ["A": hours(la) { d, h in d == 1 && h < 12 ? self.clear : nil }])!.list[0]
        XCTAssertEqual(morning.event, .sunrise); XCTAssertEqual(morning.reason, "Clear sky at sunrise")
        XCTAssertLessThan(cal(la).component(.hour, from: morning.date), 9)
        let evening = rank([gem("A")], ["A": hours(la) { d, h in d == 1 && h >= 12 ? self.clear : nil }])!.list[0]
        XCTAssertEqual(evening.event, .sunset); XCTAssertEqual(evening.reason, "Clear sky at sunset")
        XCTAssertGreaterThan(cal(la).component(.hour, from: evening.date), 15)
    }

    func testNothingPastOrTooSoonToReach() {
        // Today clear: at 4 pm only the sunset (about 5 pm) is left, and a place three hours off cannot be reached.
        let f = hours(la) { d, _ in d == 0 ? self.clear : nil }
        let close = rank([gem("A")], ["A": f])!
        XCTAssertEqual(close.list[0].event, .sunset); XCTAssertTrue(cal(la).isDate(close.list[0].date, inSameDayAs: now(la)))
        XCTAssertTrue(rank([gem("A", metres: 140_000)], ["A": f])!.poor)
    }

    func testAboveCloudsNeedsKnownGroundAndAHighSummit() {
        let f = ["P": hours(la) { d, h in d == 1 && (4...10).contains(h) ? self.fog : nil }]
        XCTAssertEqual(rank([gem("P", ele: 800, kind: .peak)], f)!.list[0].sight, .aboveClouds)
        XCTAssertTrue(rank([gem("P", ele: 800, kind: .peak)], f, ground: nil)!.poor, "ground not known: nothing said of fog below")
        XCTAssertTrue(rank([gem("P", ele: 800, kind: .peak)], f, ground: 600)!.poor, "only 200 m up")
    }

    func testNothingGoodShowsTheLeastCloudyOne() {
        let out = rank([gem("A"), gem("B")], ["A": hours(la) { _, _ in nil }, "B": hours(la) { d, _ in d == 4 ? (0.5, 0.6, 0.6) : nil }])!
        XCTAssertTrue(out.poor); XCTAssertEqual(out.list.count, 1)
        XCTAssertEqual(out.list[0].gem.name, "B")
        XCTAssertFalse(out.list[0].reason.hasPrefix("Clear"), out.list[0].reason)
        XCTAssertEqual(rank([gem("A")], ["A": hours(la, rain: 0.3) { _, _ in self.clear }])!.list[0].reason.hasPrefix("Rain possible"), true)
    }

    func testNoForecastIsNoAnswer() {
        XCTAssertNil(rank([gem("A")], [:]))
        XCTAssertNil(rank([], [:]))
        XCTAssertNil(rank([gem("A")], ["A": []]))
    }

    func testTheDaysAreThoseTheForecastReaches() {
        XCTAssertEqual(rank([gem("A")], ["A": hours(la, days: 7) { _, _ in self.clear }])!.days, 7)
        XCTAssertEqual(rank([gem("A")], ["A": hours(la, days: 14) { _, _ in self.clear }])!.days, 10)
    }

    /// A trip: days are counted and times said on the town's clock, not the phone's.
    func testAnotherTimeZone() {
        let g = gem("T", lat: 35.36, lon: 138.73)
        let out = rank([g], ["T": hours(tokyo, lat: 35.36, lon: 138.73) { d, h in d == 1 && h < 12 ? self.clear : nil }], tokyo)!.list[0]
        XCTAssertEqual(out.event, .sunrise)
        XCTAssertTrue((6...7).contains(cal(tokyo).component(.hour, from: out.date)))
        let said = BestMornings.when(out.date, now: now(tokyo), zone: tokyo, locale: Locale(identifier: "en_US"))
        XCTAssertTrue(said.hasPrefix("Tomorrow, 6:"), said); XCTAssertTrue(said.contains("AM"), said)
        let later = BestMornings.when(out.date + 8 * 86_400, now: now(tokyo), zone: tokyo, locale: Locale(identifier: "en_US"))
        XCTAssertTrue(later.hasPrefix("Wednesday, Jan 13"), later)
        XCTAssertEqual(BestMornings.zone(lat: 39.7, lon: -105, phone: la, at: now(la)), la)
        XCTAssertEqual(BestMornings.zone(lat: 35.36, lon: 138.73, phone: la, at: now(la)).secondsFromGMT(), 9 * 3600)
    }

    func testFreeSeesTheFirst() {
        let places = (0..<3).map { gem("P\($0)") }
        let list = rank(places, Dictionary(uniqueKeysWithValues: places.map { ($0.id, hours(la) { _, _ in self.clear }) }))!.list
        XCTAssertEqual(FreeTier.bestMornings, 1)
        XCTAssertEqual(FreeTier.mornings(list, pro: false), [list[0]]); XCTAssertEqual(FreeTier.mornings(list, pro: true), list)
    }

    @MainActor func testForecastsAreKeptHalfAnHour() async {
        actor Count { var n = 0; func add() { n += 1 } }
        struct Sky: SkySource { var count: Count; func hours(at place: CLLocationCoordinate2D) async throws -> [SkyHour] { await count.add(); return [SkyHour(date: .now, low: 0, mid: 0, high: 0, rain: 0, wind: 0, daylight: true)] } }
        let count = Count(), sky = Sky(count: count), store = Forecasts(), places = (0..<6).map { gem("K\($0)") }, t = Date.now
        _ = await store.hours(for: places, from: sky, now: t)
        let second = await store.hours(for: places, from: sky, now: t + 1_700)
        var n = await count.n
        XCTAssertEqual(second.count, 6); XCTAssertEqual(n, 6)
        _ = await store.hours(for: places, from: sky, now: t + 1_900)
        n = await count.n
        XCTAssertEqual(n, 12)
    }
}
