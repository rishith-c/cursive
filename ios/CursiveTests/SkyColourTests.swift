import XCTest
@testable import Cursive

/// The sky-colour program (Engine/SkyColour.swift): the sun is where the almanac says, and the colours behave like the
/// real sky at noon, under full cloud, at sunset and at midnight, with no step between one minute and the next.
final class SkyColourTests: XCTestCase {
    let lat = 37.7749, lon = -122.4194

    private func utc(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }

    func testSunAtSolarNoonInSanFrancisco() {
        for (when, expected) in [("2026-06-21T20:11:00Z", 75.7), ("2026-12-21T20:08:00Z", 28.8), ("2026-03-20T20:17:00Z", 52.0)] {
            let e = Sun.altitude(at: utc(when), lat: lat, lon: lon)
            print("sun \(when): \(String(format: "%.2f", e))°")
            XCTAssertEqual(e, expected, accuracy: 0.7, when)
        }
    }

    func testNoonClearIsBlue() {
        let s = SkyColour.at(lat: lat, lon: lon, date: utc("2026-06-21T20:11:00Z"))
        let z = SkyColour.lch(s.zenith)
        print("noon zenith hue \(Int(z.h))°, chroma \(String(format: "%.3f", z.c))")
        XCTAssertTrue((220...285).contains(z.h), "noon zenith hue \(z.h) is not blue")
        XCTAssertGreaterThan(z.c, 0.08)
    }

    func testFullCloudIsGrey() {
        let s = SkyColour.at(lat: lat, lon: lon, date: utc("2026-06-21T20:11:00Z"), low: 1, mid: 1, high: 1)
        for c in [s.zenith, s.horizon] {
            print("overcast chroma \(String(format: "%.3f", SkyColour.lch(c).c))")
            XCTAssertLessThan(SkyColour.lch(c).c, 0.02)
        }
    }

    func testClearSunsetHorizonIsOrange() {
        // 2026-06-21 sunset in San Francisco is about 03:35 UTC on the 22nd; the sun is at the horizon.
        let s = SkyColour.sky(elevation: 0)
        let h = SkyColour.lch(s.horizon)
        print("sunset horizon hue \(Int(h.h))°, chroma \(String(format: "%.3f", h.c))")
        XCTAssertTrue((35...85).contains(h.h), "sunset horizon hue \(h.h) is not orange")
        XCTAssertGreaterThan(h.c, 0.1)
        // Broken high cloud over clear low sky makes it richer, never duller.
        XCTAssertGreaterThan(SkyColour.lch(SkyColour.sky(elevation: 0, high: 0.5).horizon).c, h.c)
    }

    func testMidnightIsDark() {
        let s = SkyColour.at(lat: lat, lon: lon, date: utc("2026-06-21T08:10:00Z"))
        for c in [s.zenith, s.horizon] { XCTAssertLessThan(SkyColour.lch(c).l, 0.25) }
    }

    func testNoStepBetweenMinutes() {
        for (low, mid, high, rain) in [(0.0, 0.0, 0.0, 0.0), (0.9, 0.1, 0.2, 0.0), (0.2, 0.5, 0.5, 0.0), (1, 1, 1, 0.8)] {
            var worst = 0.0
            var last = SkyColour.at(lat: lat, lon: lon, date: utc("2026-06-21T07:00:00Z"), low: low, mid: mid, high: high, rain: rain)
            for m in 1...(24 * 60) {
                let s = SkyColour.at(lat: lat, lon: lon, date: utc("2026-06-21T07:00:00Z") + Double(m) * 60, low: low, mid: mid, high: high, rain: rain)
                worst = max(worst, OKLab.distance(s.zenith, last.zenith), OKLab.distance(s.horizon, last.horizon))
                last = s
            }
            print("largest step between minutes \(String(format: "%.4f", worst))")
            XCTAssertLessThanOrEqual(worst, 0.04)
        }
    }
}
