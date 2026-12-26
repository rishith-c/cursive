import XCTest
@testable import Cursive

/// The hour model every sky-screen direction draws from: sun position, light, sky colour, cloud sea and verdict.
final class SkyMomentTests: XCTestCase {
    // San Francisco, 21 December 2026.
    let lat = 37.78, lon = -122.42
    func at(_ hour: Int, _ minute: Int = 0) -> Date {
        var c = DateComponents(); c.year = 2026; c.month = 12; c.day = 21; c.hour = hour; c.minute = minute
        c.timeZone = TimeZone(identifier: "America/Los_Angeles")
        return Calendar(identifier: .gregorian).date(from: c)!
    }

    func testSunAtWinterNoonAndMidnight() {
        // Solar noon in SF is near 12:10 PST; the winter-solstice sun stands 90 - 37.8 - 23.4 = 28.8 degrees up, due south.
        let noon = SkyMoment.at(at(12, 10), lat: lat, lon: lon, hours: [], relief: nil)
        XCTAssertEqual(noon.sunAltitude, 28.8, accuracy: 1)
        XCTAssertEqual(noon.sunAzimuth, 180, accuracy: 3)
        XCTAssertLessThan(noon.light.y, -0.4, "light falls downward at noon")
        XCTAssertLessThan(noon.light.z, -0.4, "a southern sun throws light north; model z points south, as tile rows do")
        XCTAssertEqual(noon.lightStrength, 0.97, accuracy: 0.05)
        let night = SkyMoment.at(at(0), lat: lat, lon: lon, hours: [], relief: nil)
        XCTAssertLessThan(night.sunAltitude, -60)
        XCTAssertEqual(night.lightStrength, 0)
        XCTAssertEqual(night.grade.dim, 0.45, "night dims the photo")
        XCTAssertEqual(noon.grade.strength, 0, "noon leaves the photo neutral")
    }

    func testSunriseIsEastAndOrange() {
        let m = SkyMoment.at(at(7, 40), lat: lat, lon: lon, hours: [], relief: nil)
        XCTAssertEqual(m.sunAltitude, 3, accuracy: 3)
        XCTAssertEqual(m.sunAzimuth, 120, accuracy: 6)
        let c = SkyMoment.stripColour(altitude: m.sunAltitude)
        XCTAssertGreaterThan(c.x, c.z + 0.2, "the sunrise hour is orange on the strip")
    }

    func testVerdictAndCloudSea() {
        let hour = SkyHour(date: at(8), low: 0.95, mid: 0, high: 0, rain: 0, wind: 2, daylight: true)
        let m = SkyMoment.at(at(8, 20), lat: lat, lon: lon, hours: [hour], relief: 700)
        XCTAssertEqual(m.verdict, .good)
        let top = try! XCTUnwrap(m.cloudTop(ground: 0, summit: 784))
        XCTAssertLessThan(top, 784, "a good morning puts the cloud sea below the summit")
        let none = SkyMoment.at(at(8, 20), lat: lat, lon: lon, hours: [], relief: 700)
        XCTAssertNil(none.verdict); XCTAssertNil(none.cloudTop(ground: 0, summit: 784))
    }
}
