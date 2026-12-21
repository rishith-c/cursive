import XCTest
@testable import Cursive

/// Beach at sunset read "Poor sky" beside a "Good" day and a 9 AM to 5 PM window: the sunset hour was judged as
/// night. Places without a summit are judged while the sun is above -6 degrees, and speak in the peaks' voice.
final class OpenVerdictTests: XCTestCase {
    // Rodeo Beach, 21 December 2026: sunset 16:54 PST.
    let lat = 37.8324, lon = -122.5375
    var la: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Los_Angeles")!; return c }
    func at(_ h: Int) -> Date { la.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: h))! }

    func testTheSunsetHourIsJudgedOnItsSky() {
        // The 17:00 hour is flagged not daylight by the forecast, but the sun is only just down.
        let clear = SkyHour(date: at(17), low: 0.05, mid: 0.05, high: 0.1, rain: 0, wind: 3, daylight: false)
        XCTAssertEqual(Sky.open(clear, lat: lat, lon: lon), .good)
        XCTAssertEqual(Sky.open(SkyHour(date: at(19), low: 0, mid: 0, high: 0, rain: 0, wind: 3, daylight: false), lat: lat, lon: lon), .poor, "night")
        let m = SkyMoment.at(at(17), lat: lat, lon: lon, hours: [clear], relief: nil)
        XCTAssertEqual(m.verdict, .good)
        XCTAssertEqual(SkyScreen.openVerdict(.good, clear, sunAltitude: m.sunAltitude, morning: false, place: "Rodeo Beach"), "Clear at sunset")
    }

    func testTheWordsFollowTheData() {
        func h(_ low: Double, _ mid: Double, _ high: Double, rain: Double = 0) -> SkyHour {
            SkyHour(date: at(17), low: low, mid: mid, high: high, rain: rain, wind: 3, daylight: true)
        }
        XCTAssertEqual(SkyScreen.openVerdict(.fair, h(0.45, 0.1, 0.1), sunAltitude: -1, morning: false, place: "Rodeo Beach"), "Low cloud on the horizon")
        XCTAssertEqual(SkyScreen.openVerdict(.poor, h(0.9, 0.9, 0.9), sunAltitude: -1, morning: false, place: "Rodeo Beach"), "Overcast at sunset")
        XCTAssertEqual(SkyScreen.openVerdict(.good, h(0.1, 0.1, 0.1), sunAltitude: 30, morning: false, place: "Rodeo Beach"), "Mostly clear over Rodeo Beach")
        XCTAssertEqual(SkyScreen.openVerdict(.poor, h(0.3, 0.3, 0.3, rain: 0.6), sunAltitude: 30, morning: false, place: "Rodeo Beach"), "Rain likely over Rodeo Beach")
        XCTAssertEqual(SkyScreen.openVerdict(.good, h(0.1, 0.1, 0.1), sunAltitude: 2, morning: true, place: "Rodeo Beach"), "Clear at sunrise")
    }
}
