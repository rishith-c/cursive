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
            return SkyHour(date: date, low: s.0, mid: s.1, high: s.2, rain: rain, wind: 3, daylight: Sun.altitude(at: date, lat: lat, lon: lon) > -0.833)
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

    /// Fog nine days ahead is a guess: it doesn't open Home before a clear sunrise of this week.
    func testTheComingWeekComesFirst() {
        let places = [gem("Clear"), gem("Fog", ele: 800, kind: .peak)]
        let sky = ["Clear": hours(la) { d, _ in d == 6 ? self.clear : nil }, "Fog": hours(la) { d, h in d == 7 && (4...10).contains(h) ? self.fog : nil }]
        let out = rank(places, sky)!
        XCTAssertEqual(out.list.map(\.gem.name), ["Clear", "Fog"]); XCTAssertFalse(out.poor)
        XCTAssertEqual(out.each[6].gem.name, "Fog", "its day still has it")
        // With nothing good this week the later one is what there is.
        XCTAssertEqual(rank(places, ["Clear": hours(la) { _, _ in nil }, "Fog": sky["Fog"]!])!.list.map(\.gem.name), ["Fog"])
    }

    /// The rarest sight is not worth lightning: another day and another place lead, and its own day says why.
    func testADangerousMorningIsNeverTheBest() {
        let places = [gem("Clear"), gem("Fog", ele: 800, kind: .peak)]
        var fog = hours(la) { d, h in d == 3 && (4...10).contains(h) ? self.fog : nil }
        let clear = hours(la) { d, _ in d == 2 ? self.clear : nil }
        XCTAssertEqual(rank(places, ["Clear": clear, "Fog": fog])!.list.map(\.gem.name), ["Fog", "Clear"])
        for i in fog.indices { fog[i].danger = .ice }
        let out = rank(places, ["Clear": clear, "Fog": fog])!
        XCTAssertEqual(out.list.map(\.gem.name), ["Clear"]); XCTAssertFalse(out.poor)
        // Nothing good anywhere: what is shown is not the one to stay at home for, and a danger is said.
        let none = rank(places, ["Clear": hours(la) { _, _ in nil }, "Fog": fog])!
        XCTAssertTrue(none.poor); XCTAssertEqual(none.list.map(\.gem.name), ["Clear"])
        let only = rank([places[1]], ["Fog": fog])!
        XCTAssertTrue(only.poor); XCTAssertEqual(only.list.first?.reason, "Ice expected")
    }

    /// Ten days hold two Mondays: the later one says its date, in a sentence and in the row.
    func testADayPastAWeekSaysItsDate() {
        let us = Locale(identifier: "en_US"), at = { (day: Int) in self.cal(self.la).date(from: DateComponents(year: 2027, month: 1, day: day, hour: 7))! }
        XCTAssertTrue(BestMornings.brief(at(10), now: now(la), zone: la, locale: us).hasPrefix("Sun, 7:00"))
        XCTAssertTrue(BestMornings.brief(at(11), now: now(la), zone: la, locale: us).hasPrefix("Mon, Jan 11, 7:00"))
        XCTAssertEqual([at(10), at(11)].map { BestMornings.weekday($0, now: now(la), zone: la, locale: us) }, ["Sun", "Mon 11"])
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

    /// The row of small skies has one morning for every day of the forecast, in their order, also for a day with nothing
    /// good; and where two places are good on two days, each gets one.
    func testEveryDayHasItsBest() {
        let c = cal(la), out = rank([gem("A"), gem("B")], ["A": hours(la) { d, _ in d == 2 || d == 3 ? self.clear : nil }, "B": hours(la) { d, _ in d == 2 ? self.colour : nil }])!
        // Today's sunrise is long over: nine days are left of ten.
        let days = out.each.map { c.dateComponents([.day], from: c.startOfDay(for: self.now(la)), to: c.startOfDay(for: $0.date)).day! }
        XCTAssertEqual(days, Array(1...9))
        XCTAssertEqual(out.each[1].gem.name, "B"); XCTAssertEqual(out.each[1].sight, .colour)
        XCTAssertEqual(out.each[2].gem.name, "A"); XCTAssertEqual(out.each[2].sight, .clear)
        XCTAssertEqual(out.each[0].sight, .none); XCTAssertFalse(out.each[0].reason.isEmpty)
        // All good mornings, not only the short list: A twice, B once.
        XCTAssertEqual(out.all.map(\.gem.name).sorted(), ["A", "A", "B"]); XCTAssertEqual(out.list.count, 2)
    }

    /// Saturday and Sunday on the place's clock: the coming ones on a Monday, the ones it is on a Saturday.
    func testTheWeekend() {
        let c = cal(la), out = rank([gem("A")], ["A": hours(la) { _, _ in self.clear }])!
        let week = BestMornings.weekend(out.each, now: now(la), zone: la)
        XCTAssertEqual(week.map { c.component(.day, from: $0.date) }, [9, 10])
        let saturday = c.date(from: DateComponents(year: 2027, month: 1, day: 9, hour: 5))!
        XCTAssertEqual(BestMornings.weekend(out.each, now: saturday, zone: la).map { c.component(.day, from: $0.date) }, [9, 10])
        XCTAssertTrue(BestMornings.weekend([], now: now(la), zone: la).isEmpty)
    }

    func testOnlyMornings() {
        let morning = rank([gem("A")], ["A": hours(la) { d, h in d == 1 && h < 12 ? self.clear : nil }])!.list[0]
        XCTAssertEqual(morning.event, .sunrise); XCTAssertEqual(morning.reason, "Clear sky at sunrise")
        XCTAssertLessThan(cal(la).component(.hour, from: morning.date), 9)
        // A clear evening, or fog under a summit only after noon, is no morning.
        XCTAssertTrue(rank([gem("A")], ["A": hours(la) { d, h in d == 1 && h >= 12 ? self.clear : nil }])!.poor)
        let late = rank([gem("P", ele: 800, kind: .peak)], ["P": hours(la) { d, h in d == 1 && h >= 13 ? self.fog : nil }])!
        XCTAssertTrue(late.poor); XCTAssertLessThan(cal(la).component(.hour, from: late.list[0].date), 12)
    }

    func testNothingPastOrTooSoonToReach() {
        // Only today clear: at 4 pm its sunrise is gone.
        let f = hours(la) { d, _ in d == 0 ? self.clear : nil }
        let close = rank([gem("A")], ["A": f])!
        XCTAssertTrue(close.poor); XCTAssertGreaterThan(close.list[0].date, now(la))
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

    @MainActor func testWithoutASunriseThereIsNothingToTryAgain() async {
    let polar = Gem(candidate: Candidate(id: "polar", name: "Pole", kind: .view, metres: 0, latitude: 89.99, longitude: 0)), at = CLLocation(latitude: 89.99, longitude: 0)
    let start = Clock.now, hours = (0..<240).map { SkyHour(date: start + Double($0) * 3_600, low: 0, mid: 0, high: 0, rain: 0, wind: 1, daylight: false) }
    let m = Mornings(source: MorningsSource(here: { at }, town: { _ in nil }, places: { _ in [polar] }, ground: { _ in 0 }, sky: { FixedSky(list: hours) }, online: { true }))
    await m.load()
    XCTAssertEqual(m.state, .stopped(tr("Nothing stands out"), again: false))
    }

    // In CursiveTests/BestMorningsTests.swift, inside the class that has gem(_:), before testWithoutASunriseThereIsNothingToTryAgain
    /// The app left open for days, then no answer: mornings that have passed are never shown as the coming ones.
    func testAnAnswerLeftOpenLosesWhatHasPassed() {
        let t = Date(timeIntervalSinceReferenceDate: 820_000_000)
        func morning(_ id: String, _ hours: Double) -> BestMornings.Morning { BestMornings.Morning(gem: gem(id), date: t + hours * 3_600, event: .sunrise, sight: .clear, score: 1, reason: "Clear sky") }
        let both = [morning("a", 2), morning("b", 26)], ranked = BestMornings.Ranked(list: both, all: both, each: both, poor: false, days: 3)
        XCTAssertEqual(ranked.standing(since: t, now: t + 3_600), ranked)
        XCTAssertEqual(ranked.standing(since: t, now: t + 3 * 3_600)?.list.map(\.gem.id), ["b"])
        XCTAssertEqual(ranked.standing(since: t, now: t + 3 * 3_600)?.each.map(\.gem.id), ["b"])
        XCTAssertNil(ranked.standing(since: t, now: t + Mornings.worth), "an answer too old still stands")
        XCTAssertNil(ranked.standing(since: t + 40 * 3_600, now: t + 41 * 3_600), "nothing is left, and something is shown")
    }

    /// The cases on Home: one for each day, the best of all on its own, and no peak again while a day has another good one.
    func testCasesAreDifferentPlaces() {
        func morning(_ id: String, _ day: Int) -> BestMornings.Morning { BestMornings.Morning(gem: gem(id), date: now(la) + Double(day) * 86_400, event: .sunrise, sight: .clear, score: 1, reason: "Clear sky") }
        let a = (1...4).map { morning("a", $0) }, b = morning("b", 2), c = morning("c", 3)
        let r = BestMornings.Ranked(list: [a[0]], all: a + [b, c], each: a, poor: false, days: 5)
        XCTAssertEqual(r.cases(la).map(\.gem.id), ["a", "b", "c", "a"], "the last day has nothing else")
        // The best of all is not the one its day has in the row.
        XCTAssertEqual(BestMornings.Ranked(list: [b], all: a + [b], each: a, poor: false, days: 5).cases(la).map(\.id), [a[0].id, b.id, a[2].id, a[3].id])
        XCTAssertEqual(BestMornings.Ranked(list: [], poor: true, days: 5).cases(la), [])
    }

    /// Home opens on the answer of the last time: what was written reads back the same, with its photo.
    func testAnAnswerComesBackFromTheFile() throws {
        var place = gem("Kept", ele: 784, kind: .peak)
        place.shot = Shot(file: "a.jpg", source: .commons, credit: "Photo: Jane Doe, CC BY-SA 4.0", page: URL(string: "https://commons.example/1"), colours: ["#86E4D5"], quality: 0.8)
        let m = BestMornings.Morning(gem: place, date: Date(timeIntervalSinceReferenceDate: 820_000_000.25), event: .sunrise, sight: .clear, score: 0.9, reason: "Clear sky", relief: 700, rain: false)
        let r = BestMornings.Ranked(list: [m], all: [m], each: [m], poor: false, days: 3)
        XCTAssertEqual(try JSONDecoder().decode(BestMornings.Ranked.self, from: JSONEncoder().encode(r)), r)
    }
}
