import CoreLocation
import XCTest
@testable import Cursive

/// A time about a place is told on the place's own clock: the sunset on Mount Fuji was "11:41 PM" for somebody in San
/// Francisco (2026-12-29).
final class ZoneTests: XCTestCase {
    private let tokyo = TimeZone(identifier: "Asia/Tokyo")!, home = TimeZone(identifier: "America/Los_Angeles")!
    /// Tuesday, December 29, 2026, 1 AM in San Francisco and 6 PM in Tokyo.
    private let now = Date(timeIntervalSince1970: 1_798_534_800)
    private func fuji(_ zone: String?) -> Gem {
        Gem(candidate: Candidate(id: "fuji", name: "Mount Fuji", kind: .peak, metres: 8_380_000, latitude: 35.3606, longitude: 138.7274, ele: 3_776, zone: zone))
    }
    private func plain(_ s: String) -> String { s.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{2009}", with: " ") }

    func testTheClockOfAPlace() {
        XCTAssertEqual(fuji("Asia/Tokyo").zone, tokyo)
        XCTAssertEqual(fuji("Asia/Tokyo").calendar.timeZone, tokyo)
        XCTAssertEqual(BestMornings.zone(lat: 35.36, lon: 138.73, phone: home, at: now).secondsFromGMT(), 9 * 3_600, "until it is known, the clock that fits the longitude")
        XCTAssertEqual(BestMornings.zone(lat: 39.74, lon: -104.99, phone: home, at: now), home, "and nearby the phone's")
    }

    func testSaidOnlyWhereItDiffers() {
        XCTAssertNil(Zones.note(home, at: now, phone: home))
        XCTAssertNil(Zones.note(nil, at: now, phone: home), "a guess is not told as a fact")
        XCTAssertNil(Zones.note(TimeZone(identifier: "America/Tijuana"), at: now, phone: home), "another name, the same time")
        XCTAssertEqual(Zones.note(tokyo, at: now, phone: home), "Local time, 17 hr ahead of you")
        XCTAssertEqual(Zones.note(home, at: now, phone: tokyo), "Local time, 17 hr behind you")
        XCTAssertEqual(Zones.note(TimeZone(identifier: "Asia/Kolkata"), at: now, phone: home), "Local time, 13 hr, 30 min ahead of you")
    }

    func testTheForecastsWords() {
        // 1 to 3 PM on Wednesday in Japan, which is Tuesday evening in California.
        let w = Trail.Window(start: now + 19 * 3_600, end: now + 21 * 3_600, level: .good, cause: nil)
        XCTAssertEqual(plain(Trail.when(w, now: now, calendar: Zones.calendar(tokyo))), "Tomorrow, 1 – 3 PM")
        XCTAssertEqual(PlanMath.say(now + 19 * 3_600, now: now, calendar: Zones.calendar(tokyo)).replacingOccurrences(of: "\u{202F}", with: " "), "Wednesday 1:00 PM")
    }

    func testAPlanKeepsItsClock() throws {
        let sunset = Sun.set(on: now + 86_400, lat: 35.3606, lon: 138.7274, calendar: Zones.calendar(tokyo))!
        let plan = PlanMath.make(place: fuji("Asia/Tokyo"), wish: Wish(), moment: sunset, momentName: "Sunset", legs: Legs(), sky: nil, hours: [])
        XCTAssertEqual(plan.clock, tokyo)
        XCTAssertEqual(plan.gem.zone, tokyo)
        XCTAssertEqual(AlertPlanner.clock(plan.moment, plan.clock).prefix(2), "4:", "the sun sets on Mount Fuji at half past four in December")
        XCTAssertTrue(plan.offMessage.contains("Wednesday, December 30"), plan.offMessage)
        XCTAssertEqual(try JSONDecoder().decode(Plan.self, from: JSONEncoder().encode(plan)).clock, tokyo)
        // A plan kept before there was a clock in it.
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(plan)) as? [String: Any]); old["zone"] = nil
        XCTAssertNil(try JSONDecoder().decode(Plan.self, from: JSONSerialization.data(withJSONObject: old)).zone)
    }

    func testAMessageAboutAFarPlace() {
        let t = now + 40 * 3_600 // Thursday 10 AM in Tokyo, Wednesday 5 PM in San Francisco
        XCTAssertEqual(TripWatch.say(t, zone: tokyo).replacingOccurrences(of: "\u{202F}", with: " "), "Thursday 10:00 AM")
        var w = Watched(fuji("Asia/Tokyo"))
        XCTAssertEqual(w.calendar(Zones.calendar(home), at: now).timeZone, tokyo)
        w.zone = nil
        XCTAssertEqual(w.calendar(Zones.calendar(home), at: now).timeZone.secondsFromGMT(), 9 * 3_600)
    }

    func testTheLongDaysOfTheNorth() {
    func day(_ zone: String, _ lat: Double, _ lon: Double, _ d: Int) -> SkyDay {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: zone)!
        let start = c.date(from: DateComponents(year: 2027, month: 6, day: d))!
        return SkyDay(start: start, lat: lat, lon: lon, relief: nil, hours: (0..<24).map { SkyHour(date: start + Double($0) * 3_600, low: 0.1, mid: 0.1, high: 0.1, rain: 0, wind: 2, daylight: true) }, calendar: c)
    }
    // Oslo's last light falls at 00:27: the evening before's.
    let oslo = day("Europe/Oslo", 59.91, 10.75, 21)
    XCTAssertEqual(oslo.span.upperBound, 1_440); XCTAssertTrue(oslo.window?.minutes.contains(22 * 60 + 43) == true, "sunset can be chosen")
    XCTAssertTrue((20 * 60...22 * 60).contains(oslo.best), "the evening's golden hour")
    // Where it never gets dark, the whole day.
    XCTAssertEqual(day("Atlantic/Reykjavik", 64.15, -21.94, 10).span, 0...1_440)
    }
}

/// The height of the ground where somebody is, without telling where that is.
final class GroundTests: XCTestCase {
    func testTheLowestGroundNearby() {
        // 100 m high all over, but for a creek close by and a bay far off.
        let c = CLLocationCoordinate2D(latitude: 37.987, longitude: -122.589), p = Relief.pixel(c, zoom: 11), across = Relief.metresPerPixel(lat: c.latitude, zoom: 11)
        XCTAssertGreaterThan(across * 256, 15_000, "one square says no more than which ten miles")
        let x = Int(p.x) % 256, y = Int(p.y) % 256
        var tile = [Float](repeating: 100, count: 65_536)
        tile[((y + 200) % 256) * 256 + x] = 1
        XCTAssertEqual(Relief.low(in: tile, at: c, zoom: 11), 100, "the bay is too far to count")
        tile[min(255, y + 10) * 256 + x] = 40
        XCTAssertEqual(Relief.low(in: tile, at: c, zoom: 11), 40)
    }
    func testAtTheEdgeOfItsSquare() {
        for lon in stride(from: -122.80, through: -122.40, by: 0.013) {
            let c = CLLocationCoordinate2D(latitude: 37.9, longitude: lon)
            XCTAssertEqual(Relief.low(in: [Float](repeating: 7, count: 65_536), at: c, zoom: 11), 7)
        }
    }
}
