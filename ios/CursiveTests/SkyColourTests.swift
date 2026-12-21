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

    /// From the rose step at -3.5° to the cream at +6° the panel is warm (the approved A14 sheet is slate below -3.5°).
    func testHorizonHoursAreWarmInThePanel() {
        for e in stride(from: -3.5, through: 6.0, by: 0.5) {
            let clear = SkyColour.lch(SkyColour.panel(elevation: e))
            let fog = SkyColour.lch(SkyColour.panel(elevation: e, low: 0.9))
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
            let c = SkyColour.panel(elevation: e, low: low, mid: mid, high: high)
            let hex = String(format: "#%02x%02x%02x", Int(c.x * 255), Int(c.y * 255), Int(c.z * 255)), l = SkyColour.lch(c)
            print(String(format: "panel %02d:30  sun %6.1f°  cloud low %3.0f%% mid %3.0f%% high %3.0f%%  ", h, e, low * 100, mid * 100, high * 100) + "\(hex)  hue \(Int(l.h))° chroma \(String(format: "%.3f", l.c))")
        }
    }

    /// The panel matches the approved A14 sheet (Noon phone, /private/tmp/A14-sky.png) at 6, 7, 8, 9 am and noon: the
    /// sheet's colours sampled off the sun's curve, the sheet's own sun height and cloud at each time (daylight.js,
    /// Saturday's foggy morning). Delta E is 100 x the OKLab distance.
    func testPanelMatchesA14() {
        let sheet: [(time: String, e: Double, low: Double, mid: Double, high: Double, hex: String)] = [
            ("6:00", -16.47, 0.806, 0.187, 0.119, "1f304b"), ("7:00", -5.41, 0.907, 0.121, 0.102, "617b9e"),
            ("8:00", 4.90, 0.776, 0.093, 0.095, "e8cd9a"), ("9:00", 14.08, 0.040, 0.040, 0.070, "a7cce4"),
            ("12:00", 29.36, 0.010, 0.020, 0.040, "4d9dd5"),
        ]
        for r in sheet {
            let ours = SkyColour.panel(elevation: r.e, low: r.low, mid: r.mid, high: r.high)
            let d = 100 * OKLab.distance(ours, SkyScreen.rgb(r.hex))
            print(String(format: "A14 %@: sheet #%@, ours #%02x%02x%02x, delta E %.1f", r.time, r.hex, Int(ours.x * 255), Int(ours.y * 255), Int(ours.z * 255), d))
            XCTAssertLessThan(d, 8, r.time)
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
                let e0 = Sun.altitude(at: utc("2026-06-21T07:00:00Z") + Double(m - 1) * 60, lat: lat, lon: lon), e1 = Sun.altitude(at: utc("2026-06-21T07:00:00Z") + Double(m) * 60, lat: lat, lon: lon)
                worst = max(worst, OKLab.distance(SkyColour.panel(elevation: e1, low: low, mid: mid, high: high, rain: rain), SkyColour.panel(elevation: e0, low: low, mid: mid, high: high, rain: rain)))
                last = s
            }
            print("largest step between minutes \(String(format: "%.4f", worst))")
            XCTAssertLessThanOrEqual(worst, 0.04)
        }
    }
}
