import simd
import XCTest
@testable import Cursive

/// The land through a day: the real sun, and cloud only where a forecast says so.
@MainActor final class DayLandTests: XCTestCase {
    private let place = Point(lat: 37.9235, lon: -122.5965)
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Los_Angeles")!; return c }
    private func date(_ h: Int, _ m: Int = 0) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: h, minute: m))! }
    private func hour(_ h: Int, _ low: Double) -> SkyHour { SkyHour(date: date(h), low: low, mid: 0, high: 0, rain: 0, wind: 2, daylight: true) }
    private func day(_ hours: [SkyHour] = []) -> DayLand.Day { DayLand.Day(place: place, opens: date(7, 5), hours: hours, calendar: calendar) }

    func testItOpensAtItsHourUnderTheRealSun() {
        let d = day()
        XCTAssertEqual(d.opening, 425); XCTAssertTrue(d.span.contains(425)); XCTAssertEqual(d.date(425), date(7, 5))
        XCTAssertEqual(d.sun(Double(d.rise!)), -0.833, accuracy: 0.15); XCTAssertEqual(d.sun(Double(d.set!)), -0.833, accuracy: 0.15)
        for m in stride(from: d.span.lowerBound, through: d.span.upperBound, by: 30) {
            let real = Sun.position(at: d.date(m), lat: place.lat, lon: place.lon), cast = d.light(m).cast
            XCTAssertEqual(Double(cast.y), tan(min(80, real.altitude) * .pi / 180), accuracy: 0.001); XCTAssertEqual(Double(cast.x), sin(real.azimuth * .pi / 180), accuracy: 0.001)
        }
    }

    func testCloudComesFromTheForecastOnly() {
        let none = day(), some = day([hour(9, 0.2), hour(10, 0.8), hour(18, 1)])
        XCTAssertNil(none.cover(600)); XCTAssertEqual(none.light(600).grey, 0); XCTAssertFalse(none.words(600).contains("loud"))
        XCTAssertEqual(some.cover(570)!, (some.cover(540)! + some.cover(600)!) / 2, accuracy: 0.001)
        XCTAssertNil(some.cover(400), "before the forecast begins"); XCTAssertNil(some.cover(840), "a gap in the forecast is not filled in"); XCTAssertNil(some.cover(1_200))
        XCTAssertTrue(some.words(600).contains("Forecast: ")); XCTAssertFalse(some.words(840).contains("Forecast"))
        XCTAssertLessThan(some.light(600).shadow, none.light(600).shadow)
    }

    /// Sliding never jumps, and dark words can be read on every sky.
    func testSmoothAndReadable() {
        for d in [day(), day((5...19).map { hour($0, $0 % 2 == 0 ? 1 : 0) })] {
            var before: LandLight?
            for m in d.span {
                let l = d.light(m)
                for stop in l.sky {
                    let c = stop.colour, lin = SIMD3<Double>(c).indices.map { i -> Double in let v = Double(c[i]); return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
                    let y = 0.2126 * lin[0] + 0.7152 * lin[1] + 0.0722 * lin[2]
                    XCTAssertGreaterThan((y + 0.05) / 0.0535, 7, "\(m)")   // Kit.ink, #0c0d0f
                }
                if let b = before { for (p, q) in zip(b.sky, l.sky) { XCTAssertLessThan(simd_distance(p.colour, q.colour), 0.03, "\(m)") } }
                before = l
            }
        }
    }

    /// Where the sun does not set the whole day can be slid through.
    func testMidsummerInTheFarNorth() {
        var c = calendar; c.timeZone = TimeZone(identifier: "Europe/Oslo")!
        let june = c.date(from: DateComponents(year: 2027, month: 6, day: 21, hour: 12))!
        XCTAssertEqual(DayLand.Day(place: Point(lat: 78.2, lon: 15.6), opens: june, hours: [], calendar: c).span, 0...1440)
    }
}
