import CoreLocation
import XCTest
@testable import Cursive

/// A forecast calls the hour before a sunrise night, and that is the hour to be above the clouds for: the sunrise counts,
/// and Home, a search and the light of the day name the same minute.
@MainActor final class FirstLightTests: XCTestCase {
    private let lat = 37.929, lon = -122.578, home = TimeZone(identifier: "America/Los_Angeles")!
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = home; return c }
    /// Tuesday, December 29, 2026, noon there. The sun comes up at 7:25 or 7:26 the week after.
    private var now: Date { cal.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 12))! }
    private func at(_ day: Int, _ hour: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))! }

    /// Seven days as the services tell them: an hour is day once the sun is up at it. `fog`: how thick, by day and hour.
    private func week(_ fog: [Int: [Int: Double]]) -> [SkyHour] {
        (0..<168).map { n in
            let date = cal.date(byAdding: .hour, value: n, to: at(29, 0))!, d = 29 + n / 24, low = fog[d]?[n % 24]
            return SkyHour(date: date, low: low ?? 0.3, mid: low == nil ? 0.8 : 0.05, high: 0.1, rain: 0, wind: 3, daylight: Sun.altitude(at: date, lat: lat, lon: lon) > -0.833)
        }
    }
    private func ask(_ words: String, _ hours: [SkyHour], drive metres: Double = 20_000) -> SkyCall {
        Sky.aboveClouds(hours, relief: 700, for: Wish.template(words), lat: lat, lon: lon, first: now + PlanMath.lead(nil, metres: metres), now: now, calendar: cal)
    }
    private func clock(_ t: Date?) -> String { t.map { let c = cal.dateComponents([.day, .hour, .minute], from: $0); return "\(c.day!) \(c.hour!):\(String(format: "%02d", c.minute!))" } ?? "none" }
    private var peak: Gem { Gem(candidate: Candidate(id: "p", name: "East Peak", kind: .peak, metres: 20_000, latitude: lat, longitude: lon, ele: 784)) }

    func testTheHourOfTheSunriseIsLight() {
        let hours = week([30: [6: 0.9, 7: 0.95, 8: 0.9]]), seven = hours.first { $0.date == at(30, 7) }!, six = hours.first { $0.date == at(30, 6) }!
        XCTAssertFalse(seven.daylight, "the forecast calls it night")
        XCTAssertEqual(Sky.chance(seven, relief: 700), .poor); XCTAssertEqual(Sky.chance(seven, relief: 700, lat: lat, lon: lon), .good)
        XCTAssertEqual(Sky.chance(six, relief: 700, lat: lat, lon: lon), .poor, "an hour and a half before the sun it is night")
    }

    /// Home's morning, the answer to a sentence and the light of the day: one minute, and it is the sunrise.
    func testEveryPageNamesTheSunrise() throws {
        let hours = week([30: [6: 0.9, 7: 0.95, 8: 0.9, 9: 0.9]])
        let ranked = try XCTUnwrap(BestMornings.rank(places: [peak], forecasts: ["p": hours], now: now, zone: home, ground: 20))
        let first = try XCTUnwrap(ranked.list.first)
        XCTAssertEqual(first.event, .aboveClouds); XCTAssertEqual(clock(first.date), "30 7:25")
        for words in ["above the clouds", "sunrise above the clouds", "a peak above the clouds tomorrow"] { XCTAssertEqual(clock(ask(words, hours).hour), "30 7:25", words) }
        let day = SkyDay(start: at(30, 0), lat: lat, lon: lon, relief: 700, hours: hours, calendar: cal)
        XCTAssertEqual(clock(day.date(day.best)), "30 7:25")
        XCTAssertEqual(SkyMoment.at(day.date(day.best), lat: lat, lon: lon, hours: hours, relief: 700).verdict, .good)
        XCTAssertEqual(PlanMath.verdict(at: first.date, sky: SkyCall(chance: .good, hour: first.date, reason: "", relief: 700), hours: hours, ele: 784, lat: lat, lon: lon), .good)
    }

    /// "Sunrise above the clouds" is no afternoon, however thick the fog is then.
    func testTheSunriseThatWasAskedFor() {
        let hours = week([30: [14: 1], 31: [7: 0.85, 8: 0.85]])
        XCTAssertEqual(clock(ask("sunrise above the clouds", hours).hour), clock(Sun.rise(on: at(31, 0), lat: lat, lon: lon, calendar: cal)))
        XCTAssertEqual(clock(ask("above the clouds", hours).hour), "30 14:00", "no time was named: the thickest fog of the week")
        // A sunset is asked for in the same way.
        XCTAssertEqual(clock(ask("sunset above the clouds", week([30: [7: 1, 8: 1], 31: [16: 0.85, 17: 0.85]])).hour), clock(Sun.set(on: at(31, 0), lat: lat, lon: lon, calendar: cal)))
        // Fog at no sunrise: the hour that has it, and it says itself which.
        XCTAssertEqual(clock(ask("sunrise above the clouds", week([30: [10: 0.9]])).hour), "30 10:00")
        XCTAssertEqual(ask("sunrise above the clouds", week([:])).chance, .poor)
    }

    /// The clock has seconds. Fog that is there now is not lost for them: the first minute is the one after them.
    func testFogThatIsThereNow() {
        let hours = week([30: [7: 0.9, 8: 0.9, 9: 0.9, 10: 0.9, 11: 0.9, 12: 0.9]])
        for seconds in [0.0, 1, 23, 59] {
            let now = at(30, 9) + 20 * 60 + seconds, first = now + 47 * 60
            let sky = Sky.aboveClouds(hours, relief: 700, for: Wish.template("above the clouds today"), lat: lat, lon: lon, first: first, now: now, calendar: cal)
            XCTAssertEqual(sky.chance, .good, "\(seconds) s"); XCTAssertEqual(clock(sky.hour), seconds == 0 ? "30 10:07" : "30 10:08")
            XCTAssertGreaterThanOrEqual(sky.hour ?? .distantPast, first)
            let ranked = BestMornings.rank(places: [peak], forecasts: ["p": hours], now: first - PlanMath.lead(nil, metres: 20_000), zone: home, ground: 20)
            XCTAssertEqual(ranked?.list.contains { $0.event == .aboveClouds && cal.component(.day, from: $0.date) == 30 }, true, "\(seconds) s: Home lost today's fog")
        }
    }

    /// Nearer the equator night ends fast: at six it is still dark for a sunrise at 6:29, and that hour is the one it is told by.
    func testASunriseLateInItsHour() throws {
        var there = Calendar(identifier: .gregorian); there.timeZone = TimeZone(identifier: "Pacific/Honolulu")!
        let la = 20.71, lo = -156.253, start = there.date(from: DateComponents(year: 2026, month: 3, day: 19))!
        let rise = try XCTUnwrap(Sun.rise(on: start, lat: la, lon: lo, calendar: there)); XCTAssertEqual(there.dateComponents([.hour, .minute], from: rise), DateComponents(hour: 6, minute: 29))
        XCTAssertLessThan(Sun.altitude(at: start + 6 * 3600, lat: la, lon: lo), -6, "still dark at six")
        for thick in [[5, 6, 7, 8], [6]] {
            let hours = (0..<24).map { SkyHour(date: start + Double($0) * 3600, low: thick.contains($0) ? 0.95 : 0.3, mid: thick.contains($0) ? 0.05 : 0.8, high: 0.1, rain: 0, wind: 3, daylight: (7...18).contains($0)) }
            let day = SkyDay(start: start, lat: la, lon: lo, relief: 2_900, hours: hours, calendar: there)
            XCTAssertEqual(day.best, day.minute(rise), "\(thick)"); XCTAssertEqual(day.moment(.aboveClouds)?.good, true)
            XCTAssertEqual(SkyMoment.at(day.date(day.best), lat: la, lon: lo, hours: hours, relief: 2_900).verdict, .good)
        }
    }

    /// Whatever the hours say, the time that is named has light to see by, all year and everywhere.
    func testNeverInTheDark() {
        for (la, lo, zone) in [(37.929, -122.578, "America/Los_Angeles"), (20.71, -156.253, "Pacific/Honolulu"), (-8.24, 115.38, "Asia/Makassar"), (46.5, 8, "Europe/Zurich"), (12.42, 75.74, "Asia/Kolkata")] {
            var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: zone)!
            for d in stride(from: 0, to: 365, by: 9) {
                let start = c.date(byAdding: .day, value: d, to: c.date(from: DateComponents(year: 2026, month: 1, day: 1))!)!, utc = Date(timeIntervalSince1970: (start.timeIntervalSince1970 / 3600).rounded(.up) * 3600)
                for one in [5, 6, 17, 18, 19] {
                    let hours = (0..<24).map { let t = utc + Double($0) * 3600; return SkyHour(date: t, low: c.component(.hour, from: t) == one ? 0.95 : 0.3, mid: c.component(.hour, from: t) == one ? 0.05 : 0.8, high: 0, rain: 0, wind: 3, daylight: Sun.altitude(at: t, lat: la, lon: lo) > -0.833) }
                    let day = SkyDay(start: start, lat: la, lon: lo, relief: 900, hours: hours, calendar: c)
                    XCTAssertGreaterThan(Sun.altitude(at: day.date(day.best), lat: la, lon: lo), -6.05, "\(zone) day \(d), fog at \(one)")
                }
            }
        }
    }

    /// In India the hours of a forecast fall on the half hour: a good one is named by its own time, and the day is not lost.
    func testHoursOnTheHalfHour() {
        for (zone, la, lo, past) in [("Asia/Kolkata", 12.42, 75.74, 30), ("Asia/Kathmandu", 27.8, 86.7, 45), ("America/Los_Angeles", 37.929, -122.578, 0)] {
            var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: zone)!
            let start = c.date(from: DateComponents(year: 2026, month: 12, day: 30))!, first = start + Double(past) * 60
            let hours = (0..<24).map { SkyHour(date: first + Double($0) * 3600, low: [8, 9].contains($0) ? 0.95 : 0.3, mid: [8, 9].contains($0) ? 0.05 : 0.8, high: 0.1, rain: 0, wind: 3, daylight: (7...17).contains($0)) }
            let day = SkyDay(start: start, lat: la, lon: lo, relief: 900, hours: hours, calendar: c)
            XCTAssertEqual(day.best, 8 * 60 + past, zone); XCTAssertEqual(day.moment(.aboveClouds)?.good, true, zone)
            XCTAssertEqual(day.window?.minutes, (8 * 60 + past)...(10 * 60 + past), zone)
            XCTAssertEqual(SkyMoment.at(day.date(day.best), lat: la, lon: lo, hours: hours, relief: 900).verdict, .good, zone)
        }
    }

    func testTheWishKeepsTheLight() {
        XCTAssertEqual(Wish.template("sunrise above the clouds").light, .sunrise); XCTAssertEqual(Wish.template("sunset above the clouds").light, .sunset)
        XCTAssertNil(Wish.template("above the clouds").light)
        // Without the clouds the mood says it, as before.
        let plain = Wish.template("a peak for sunrise"); XCTAssertEqual(plain.mood, .sunrise); XCTAssertNil(plain.light)
        XCTAssertEqual(Wish.template("sunrise above the clouds").parts, ["Above the clouds", "at sunrise"])
        // Without a forecast it is the sunset, not the sunrise, when that was said.
        let t = PlanMath.moment(for: Wish.template("sunset above the clouds"), sky: nil, hours: [], lat: lat, lon: lon, now: now, ready: 0, calendar: cal)
        XCTAssertEqual(t.map { cal.component(.hour, from: $0.0) }, 16); XCTAssertEqual(t?.1, "Sunset")
    }

    /// A day that was named is the day the answer is about; a better one is said beside it.
    func testADayThatWasNamed() async {
        struct One: SkySource { var hours: [SkyHour]; func hours(at place: CLLocationCoordinate2D) async throws -> [SkyHour] { hours } }
        let here = CLLocation(coordinate: .init(latitude: 37.77, longitude: -122.42), altitude: 20, horizontalAccuracy: 5, verticalAccuracy: 5, timestamp: now)
        func answer(_ words: String, _ fog: [Int: [Int: Double]]) async -> Answer {
            var a = Answer(wish: Wish.template(words), byModel: false, pick: peak); await Asker.sky(&a, here: here, source: One(hours: week(fog)), now: now); return a
        }
        let friday = await answer("above the clouds tomorrow", [31: [7: 0.95, 8: 0.95]])
        XCTAssertEqual(friday.sky?.chance, .poor); XCTAssertNil(friday.sky?.hour)
        XCTAssertEqual(friday.notes, ["East Peak has the better chance of clouds below: Thursday morning."])
        let none = await answer("above the clouds tomorrow", [:])
        XCTAssertEqual(none.notes, ["No day this week looks likely for being above the clouds. Here is the highest view instead."])
        let there = await answer("above the clouds tomorrow", [30: [7: 0.95, 8: 0.95], 31: [7: 1, 8: 1]])
        XCTAssertEqual(clock(there.sky?.hour), "30 7:25"); XCTAssertEqual(there.notes, [])
    }

    /// The hours named under the day's line, each under its own place.
    func testTheHoursUnderTheLine() {
        XCTAssertEqual(WeatherPage.marks(24, few: false), [0, 6, 12, 18, 23]); XCTAssertEqual(WeatherPage.marks(24, few: true), [0, 12, 23])
        XCTAssertEqual(WeatherPage.marks(15, few: false), [0, 4, 8, 12]); XCTAssertEqual(WeatherPage.marks(1, few: false), [0]); XCTAssertEqual(WeatherPage.marks(3, few: false), [0, 1, 2])
    }
}
