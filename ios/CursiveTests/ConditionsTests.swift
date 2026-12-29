import CoreLocation
import XCTest
@testable import Cursive

/// How good a trail is to be on, and how hard the walk is.
@MainActor final class ConditionsTests: XCTestCase {
    private let lat = 37.93, lon = -122.58
    private var pacific: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Los_Angeles")!; return c }
    /// 1 July 2026, on the hour, in California.
    private func at(_ h: Int, day: Int = 1) -> Date { pacific.date(from: DateComponents(year: 2026, month: 7, day: day, hour: h))! }
    private func hour(_ d: Date, _ change: (inout TrailHour) -> Void = { _ in }) -> TrailHour {
        var h = TrailHour(date: d, temp: 15, feels: 15, wind: 2, gust: 4, rain: 0, rainMM: 0, snowCM: 0, humidity: 0.5, uv: 3, visibility: 20_000, cloud: 0.1)
        change(&h); return h
    }

    func testTheWorstThingDecidesAnHour() {
        func judged(_ change: (inout TrailHour) -> Void) -> Trail.Hour { Trail.judge(hour(at(10), change)) }
        XCTAssertEqual(judged { _ in }, .init(level: .good, why: nil))
        XCTAssertEqual(judged { $0.rain = 0.35 }, .init(level: .fair, why: "Maybe rain"))
        XCTAssertEqual(judged { $0.rain = 0.7; $0.gust = 12 }, .init(level: .poor, why: "Rain"))
        XCTAssertEqual(judged { $0.thunder = true; $0.rain = 0.9 }, .init(level: .stop, why: "Thunderstorms"))
        XCTAssertEqual(judged { $0.gust = nil; $0.wind = 23 }, .init(level: .stop, why: "Violent wind"), "the wind stands in for an unknown gust")
        XCTAssertEqual(judged { $0.feels = 40 }.level, .stop)
        XCTAssertEqual(judged { $0.feels = -9 }.level, .poor)
        XCTAssertEqual(judged { $0.visibility = nil }.level, .good, "unknown is not fog")
        XCTAssertEqual(judged { $0.snowCM = 0.5; $0.rain = 0.9 }.why, "Snow", "snow is not called rain")
    }

    func testTheBestStretchIsWholeAndInLight() throws {
        // Rain until noon, then clear: the first three clear hours, never one with a wet hour in it.
        let list = (0..<24).map { h in hour(at(h)) { if h < 12 { $0.rain = 0.8 } } }
        let w = try XCTUnwrap(Trail.best(list, lasting: 3, from: at(6), within: 36 * 3_600, lat: lat, lon: lon))
        XCTAssertEqual(w.level, .good); XCTAssertEqual(w.start, at(12)); XCTAssertEqual(w.end, at(15))
        // All of the good hours are at night: none of them is offered.
        let night = (0..<24).map { h in hour(at(h)) { if (4..<22).contains(h) { $0.thunder = true } } }
        XCTAssertEqual(Trail.best(night, lasting: 2, from: at(0), within: 86_400, lat: lat, lon: lon)?.level, .stop)
        XCTAssertNil(Trail.best([], lasting: 2, from: at(0), within: 86_400, lat: lat, lon: lon))
        XCTAssertNil(Trail.best([hour(at(10))], lasting: 2, from: at(0), within: 86_400, lat: lat, lon: lon), "shorter than the walk")
    }

    func testTheStretchNeverStartsInThePast() throws {
        let now = at(10) + 1_800, w = try XCTUnwrap(Trail.best((0..<24).map { hour(at($0)) }, lasting: 2, from: now, within: 86_400, lat: lat, lon: lon))
        XCTAssertGreaterThanOrEqual(w.start, now)
    }

    func testGround() {
        func past(_ mm: Double, temp: Double = 12, snow: Double = 0) -> [TrailHour] { (0..<48).map { i in hour(at(0) + Double(i) * 3_600) { $0.rainMM = mm; $0.temp = temp; $0.snowCM = snow } } }
        XCTAssertEqual(Trail.ground(past(0), ahead: nil), .dry)
        XCTAssertEqual(Trail.ground(past(0.1), ahead: nil), .damp)
        XCTAssertEqual(Trail.ground(past(1), ahead: nil), .muddy)
        XCTAssertEqual(Trail.ground(past(0.1, temp: -3), ahead: nil), .icy)
        XCTAssertEqual(Trail.ground(past(0, temp: -3, snow: 0.2), ahead: nil), .snowy)
        XCTAssertNil(Trail.ground([], ahead: nil), "nothing is said when the last two days are not known")
    }

    func testVerdictSaysWhatToDo() throws {
        let now = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: .now)!
        func said(_ kind: String) throws -> Trail.Verdict { try XCTUnwrap(Trail.verdict(Dump.trailFixture(kind, now: now), lasting: 2, now: now, lat: lat, lon: lon)) }
        let good = try said("good")
        XCTAssertEqual(good.level, .good); XCTAssertEqual(good.line, "Good, dry and calm"); XCTAssertTrue(good.title.hasPrefix("To"), good.title)
        XCTAssertEqual(try said("fair").line, "Fair, windy"); XCTAssertEqual(try said("poor").line, "Poor, rain")
        XCTAssertEqual(try said("storm").title, "Thunderstorms expected"); XCTAssertEqual(try said("ice").title, "Ice likely on the trail"); XCTAssertEqual(try said("warning").title, "High Wind Warning")
        // Neither a warning nor the ground says when it ends, so no better time is named.
        for bad in ["ice", "warning"] { XCTAssertEqual(try said(bad).line, "Pick another time", bad) }
        for bad in ["storm", "ice", "warning"] { XCTAssertEqual(try said(bad).level, .stop, bad) }
        // A very hot day still has its early hours: they are what it names, and it says that they are poor.
        XCTAssertEqual(try said("heat").line, "Poor, very hot")
        for kind in ["good", "fair", "poor", "storm", "ice", "heat", "warning"] {
            let v = try said(kind)
            XCTAssertFalse(([v.title, v.line] + v.details).joined().localizedCaseInsensitiveContains("safe"), "never called safe")
            XCTAssertLessThanOrEqual(v.title.count, 30, "a glance: \(v.title)"); XCTAssertLessThanOrEqual(v.details.count, 3)
        }
    }

    /// Storms today and tomorrow, clear after: the danger, and when it is better.
    func testADangerOffersTheNextGoodTime() throws {
        let list = (0..<96).map { i in hour(at(0) + Double(i) * 3_600) { $0.thunder = i < 48 } }
        let v = try XCTUnwrap(Trail.verdict(TrailWeather(hours: list), lasting: 2, now: at(6), lat: lat, lon: lon))
        XCTAssertEqual(v.level, .stop); XCTAssertTrue(v.line.hasPrefix("Better "), v.line); XCTAssertTrue(v.line.contains("AM") || v.line.contains("PM"), v.line); XCTAssertEqual(v.details, [])
    }

    /// A chosen sunrise is judged where it is, in the dark or not, never moved to a nicer hour.
    func testAChosenTimeIsKept() throws {
        let list = (0..<48).map { i in hour(at(0) + Double(i) * 3_600) { if i < 8 { $0.rain = 0.9 } } }
        let v = try XCTUnwrap(Trail.verdict(TrailWeather(hours: list), lasting: 2, at: at(4) + 1_200, now: at(1), lat: lat, lon: lon))
        XCTAssertEqual(v.window.start, at(4)); XCTAssertEqual(v.line, "Poor, rain")
    }

    /// Today's warning and today's ice count for tomorrow, and say nothing about a morning five days off.
    func testTodaysDangerIsNotNextWeeks() throws {
        let warning = TrailWarning(title: "Winter Storm Warning", source: "National Weather Service", severe: true)
        let icy = (0..<48).map { i in hour(at(0) - Double(48 - i) * 3_600) { $0.rainMM = 0.2; $0.temp = -3 } }
        let ahead = (0..<240).map { i in hour(at(0) + Double(i) * 3_600) { $0.temp = -1; $0.feels = 4 } }
        func said(_ days: Double, warned: Bool) throws -> Trail.Verdict {
            try XCTUnwrap(Trail.verdict(TrailWeather(past: icy, hours: ahead, warnings: warned ? [warning] : []), lasting: 2, at: at(7) + days * 86_400, now: at(0) + 60, lat: lat, lon: lon))
        }
        XCTAssertEqual(try said(1, warned: true).title, "Winter Storm Warning"); XCTAssertEqual(try said(1, warned: false).title, "Ice likely on the trail")
        for warned in [true, false] { XCTAssertEqual(try said(5, warned: warned).level, .good, "warned \(warned)") }
    }

    /// The sky and the trail judge one hour the same: what would stop an outing is never a good chance, however fine the light.
    func testAFineSkyInADangerIsNoChance() {
        let sky = (0..<24).map { i in SkyHour(date: at(i), low: 0.95, mid: 0.05, high: 0.1, rain: 0, wind: 3, daylight: true) }
        let trail = (0..<24).map { i in hour(at(i)) { if i == 14 { $0.thunder = true }; if i == 6 { $0.rain = 0.9 } } }
        let marked = Trail.marked(sky, by: TrailWeather(hours: trail), now: at(0))
        XCTAssertEqual((0..<24).filter { marked[$0].danger != nil }, Array(11...17), "three hours before it to three after")
        XCTAssertEqual(marked[12].danger, .storm)
        for (i, open) in [(8, true), (14, false)] {
            XCTAssertEqual(Sky.chance(marked[i], relief: 900), open ? .good : .poor, "\(i)")
            var clear = marked[i]; clear.low = 0.05
            XCTAssertEqual(Sky.open(clear), open ? .good : .poor, "\(i)")
        }
        XCTAssertNil(marked[6].danger, "rain is not a danger"); XCTAssertEqual(Trail.marked(sky, by: TrailWeather(hours: []), now: at(0)), sky)
        // It says why, and names another hour.
        XCTAssertEqual(Sky.summitVerdict(.poor, marked[14], sunAltitude: 40, morning: false, window: false, place: "Top"), "Thunderstorms expected")
        XCTAssertEqual(Sky.openVerdict(.poor, marked[14], sunAltitude: 40, morning: false, place: "Top"), "Thunderstorms expected")
        XCTAssertEqual(Sky.aboveClouds([marked[14]], relief: 900, now: at(0)).reason, "Thunderstorms expected")
        let best = Sky.aboveClouds(marked, relief: 900, now: at(10)).hour
        XCTAssertNotNil(best); XCTAssertNil(marked.first { $0.date == best }?.danger, "the hour it names is one of the others")
    }

    /// A severe warning and icy ground count for two days, as on the place's own page, and not for next week.
    func testWarningsAndIcyGroundReachTheSky() {
        let now = at(0) + 60, sky = (0..<120).map { i in SkyHour(date: at(0) + Double(i) * 3_600, low: 0.1, mid: 0.1, high: 0.1, rain: 0, wind: 3, daylight: true) }
        let cold = (0..<120).map { i in hour(at(0) + Double(i) * 3_600) { $0.temp = -1; $0.feels = 4 } }, wet = (1...48).map { i in hour(at(0) - Double(i) * 3_600) { $0.rainMM = 0.2; $0.temp = -3 } }
        func warning(_ severe: Bool) -> TrailWarning { TrailWarning(title: "Wind", source: "National Weather Service", severe: severe) }
        for (weather, danger) in [(TrailWeather(hours: cold, warnings: [warning(true)]), Trail.Cause.warned), (TrailWeather(past: wet, hours: cold), .icyGround)] {
            let marked = Trail.marked(sky, by: weather, now: now)
            XCTAssertEqual(marked[30].danger, danger); XCTAssertNil(marked[100].danger); XCTAssertEqual(Sky.open(marked[30]), .poor); XCTAssertEqual(Sky.open(marked[100]), .good)
            // The place's own page says the same of both.
            for i in [30, 100] { XCTAssertEqual(Trail.verdict(weather, lasting: 2, at: sky[i].date, now: now, lat: lat, lon: lon)?.level == .stop, marked[i].danger != nil, "\(danger) \(i)") }
        }
        XCTAssertEqual(Trail.Cause.icyGround.expected, "Ice likely on the trail")
        XCTAssertEqual(Trail.marked(sky, by: TrailWeather(hours: cold, warnings: [warning(false)]), now: now), sky, "a small warning is told on the page and stops nobody")
    }

    func testUnits() {
        XCTAssertEqual(Trail.degrees(20, locale: Locale(identifier: "en_US")), "68°"); XCTAssertEqual(Trail.degrees(20, locale: Locale(identifier: "de_DE")), "20°")
        XCTAssertEqual(Trail.speed(10, locale: Locale(identifier: "en_US")), "22 mph"); XCTAssertEqual(Trail.speed(10, locale: Locale(identifier: "de_DE")), "36 km/h")
    }

    /// Apple Maps names official warnings on the way; anything else it says is not one, and none changes a verdict.
    func testAWarningOnTheWayIsRead() throws {
        let w = try XCTUnwrap(TrailWarning(notice: "Your route may be affected by High Wind Warning. Issued by National Weather Service."))
        XCTAssertEqual(w.title, "High Wind Warning"); XCTAssertEqual(w.source, "On the drive · National Weather Service"); XCTAssertFalse(w.severe)
        for other in ["", "This route has tolls.", "Your destination may be closed when you arrive."] { XCTAssertNil(TrailWarning(notice: other), other) }
    }

    func testOpenMeteoIsReadWithoutTheEmptyHours() throws {
        let now = at(12), t = now.timeIntervalSince1970
        let json = """
        {"hourly":{"time":[\(t - 7200),\(t),\(t + 3600)],"temperature_2m":[10,12,null],"apparent_temperature":[9,null,null],"wind_speed_10m":[2,3,null],"wind_gusts_10m":[null,8,null],
        "precipitation_probability":[0,40,null],"rain":[1.5,0,null],"showers":[0.5,0,null],"snowfall":[0,0,null],"relative_humidity_2m":[50,60,null],"uv_index":[1,3.6,null],"visibility":[900,20000,null],"cloud_cover":[10,20,null],"weather_code":[61,95,null]}}
        """
        let w = try OpenMeteoTrail.parse(Data(json.utf8), now: now)
        XCTAssertEqual(w.hours.count, 1); XCTAssertEqual(w.past.count, 2); XCTAssertEqual(w.past[0].rainMM, 2)
        XCTAssertEqual(w.hours[0].feels, 12, "the air stands in"); XCTAssertTrue(w.hours[0].thunder); XCTAssertEqual(w.hours[0].uv, 4); XCTAssertNil(w.past[0].gust)
    }

    func testAWalkInNumbers() throws {
        // 2 km one way, 200 m up on an even slope.
        let heights = (0...100).map { 100 + Double($0) * 2 }, h = try XCTUnwrap(Hike(heights: heights, metres: 2_000))
        XCTAssertEqual(h.up, 196, accuracy: 6); XCTAssertEqual(h.down, 0); XCTAssertEqual(h.steepest, 0.1, accuracy: 0.005)
        // Tobler: 3.55 km/h up and 5.04 km/h down on a slope of 10 %.
        XCTAssertEqual(h.seconds / 60, 2 / 3.55 * 60 + 2 / 5.04 * 60, accuracy: 1.5)
        XCTAssertEqual(h.effort, .moderate)
        // 4,000 m in 57.6 min is 69 m a minute with 3.4 m of climb: 3.5 + 6.9 + 6.1 ml of oxygen a kilo, 5 kcal a litre.
        XCTAssertEqual(h.energy(), 333, accuracy: 10); XCTAssertGreaterThan(h.energy(kilos: 90), h.energy())
        XCTAssertEqual(h.water(feels: 15), 0.5); XCTAssertEqual(h.water(feels: 32), 1)
        // The land's noise is not a climb.
        XCTAssertEqual(try XCTUnwrap(Hike(heights: (0...100).map { $0 % 2 == 0 ? 10 : 12 }, metres: 2_000)).climb, 0)
        XCTAssertNil(Hike(heights: [1, 2], metres: 2_000)); XCTAssertNil(Hike(heights: heights, metres: 50), "at the road")
        // A dip on the way there is climbed on the way back.
        let dip = try XCTUnwrap(Hike(heights: (0...100).map { abs(Double($0) - 50) * 2 }, metres: 2_000)); XCTAssertEqual(dip.climb, dip.up + dip.down); XCTAssertGreaterThan(dip.down, 80)
    }
}
