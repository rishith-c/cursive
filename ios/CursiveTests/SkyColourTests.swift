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

    /// Hue is warm: orange through red to pink.
    private func warm(_ h: Double) -> Bool { h < 95 || h > 300 }

    func testHorizonHoursAreWarmInThePanel() {
        for e in stride(from: -6.0, through: 6.0, by: 0.5) {
            let clear = SkyColour.lch(SkyColour.band(SkyColour.sky(elevation: e), elevation: e))
            let fog = SkyColour.lch(SkyColour.band(SkyColour.sky(elevation: e, low: 0.9), elevation: e))
            XCTAssertTrue(warm(clear.h), "clear panel at \(e)° has hue \(clear.h)")
            XCTAssertGreaterThan(clear.c, 0.06, "clear panel at \(e)° is weak")
            XCTAssertTrue(warm(fog.h), "foggy panel at \(e)° has hue \(fog.h)")
            XCTAssertLessThan(fog.c, clear.c, "fog does not pale the panel at \(e)°")
        }
    }

    /// The panel for 20 December at East Peak, one row an hour with a foggy morning, for reading by eye.
    func testPrintTheDay() {
        let peak = (lat: 37.9235, lon: -122.5965)
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let day = cal.date(from: DateComponents(year: 2026, month: 12, day: 20))!
        for h in 6...18 {
            let d = cal.date(byAdding: .minute, value: h * 60 + 30, to: day)!
            let low = h < 10 ? 0.8 : 0.1, mid = 0.1, high = h > 15 ? 0.4 : 0.1
            let e = Sun.altitude(at: d, lat: peak.lat, lon: peak.lon)
            let c = SkyColour.band(SkyColour.at(lat: peak.lat, lon: peak.lon, date: d, low: low, mid: mid, high: high), elevation: e)
            let hex = String(format: "#%02x%02x%02x", Int(c.x * 255), Int(c.y * 255), Int(c.z * 255)), l = SkyColour.lch(c)
            print(String(format: "panel %02d:30  sun %6.1f°  cloud low %3.0f%% mid %3.0f%% high %3.0f%%  ", h, e, low * 100, mid * 100, high * 100) + "\(hex)  hue \(Int(l.h))° chroma \(String(format: "%.3f", l.c))")
        }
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
                let e0 = Sun.altitude(at: utc("2026-06-21T07:00:00Z") + Double(m - 1) * 60, lat: lat, lon: lon), e1 = Sun.altitude(at: utc("2026-06-21T07:00:00Z") + Double(m) * 60, lat: lat, lon: lon)
                worst = max(worst, OKLab.distance(SkyColour.band(s, elevation: e1), SkyColour.band(last, elevation: e0)))
                last = s
            }
            print("largest step between minutes \(String(format: "%.4f", worst))")
            XCTAssertLessThanOrEqual(worst, 0.04)
        }
    }
}
