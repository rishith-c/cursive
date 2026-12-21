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

    func testFullCloudIsPaleNotGrey() {
        // Under full cloud the hour keeps its hue, paler and weaker: noon a pale grey-blue, sunset a pale peach.
        for e in [40.0, 0.0] {
            let clear = SkyColour.sky(elevation: e), cloud = SkyColour.sky(elevation: e, low: 1, mid: 1, high: 1)
            for (a, b) in [(clear.zenith, cloud.zenith), (clear.horizon, cloud.horizon)] {
                let ca = SkyColour.lch(a), cb = SkyColour.lch(b)
                print("elevation \(e): clear chroma \(String(format: "%.3f", ca.c)), overcast \(String(format: "%.3f", cb.c)), hue \(Int(ca.h))° -> \(Int(cb.h))°")
                XCTAssertLessThanOrEqual(cb.c, ca.c * 0.3 + 0.001)
                XCTAssertGreaterThan(cb.c, ca.c * 0.15)
                XCTAssertLessThan(abs(ca.h - cb.h), 3)
            }
        }
    }

    /// The computed top (zenith to horizon, as the gradient blends) is never violet: no colour with hue 250-320° has
    /// chroma above 0.08, at any sun height, cloud or rain.
    func testComputedTopIsNeverViolet() {
        var worst = (c: 0.0, e: 0.0, h: 0.0)
        for e in stride(from: -20.0, through: 70.0, by: 0.25) {
            for (low, mid, high, rain) in [(0.0, 0.0, 0.0, 0.0), (0.9, 0.1, 0.1, 0.0), (0.2, 0.5, 0.5, 0.0), (0, 0, 0.5, 0), (1.0, 1.0, 1.0, 0.8)] {
                let s = SkyColour.sky(elevation: e, low: low, mid: mid, high: high, rain: rain)
                for i in 0...20 {
                    let l = SkyColour.lch(s.zenith + (s.horizon - s.zenith) * (Double(i) / 20))
                    if (250...320).contains(l.h), l.c > worst.c { worst = (l.c, e, l.h) }
                }
            }
        }
        print(String(format: "most violet in the computed top: chroma %.3f at %.1f° (hue %.0f°)", worst.c, worst.e, worst.h))
        XCTAssertLessThanOrEqual(worst.c, 0.08)
    }

    func testPhotoLight() {
        XCTAssertEqual(SkyColour.light(of: [[0.98, 0.62, 0.30], [0.85, 0.45, 0.30], [0.30, 0.20, 0.25]]), .golden)
        XCTAssertEqual(SkyColour.light(of: [[0.55, 0.66, 0.80], [0.40, 0.48, 0.30], [0.80, 0.84, 0.88]]), .day)
        XCTAssertEqual(SkyColour.light(of: [[0.05, 0.07, 0.15], [0.10, 0.12, 0.22], [0.20, 0.20, 0.30]]), .night)
        XCTAssertEqual(SkyColour.light(elevation: -10), .night)
        XCTAssertEqual(SkyColour.light(elevation: 2), .golden)
        XCTAssertEqual(SkyColour.light(elevation: 30), .day)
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
