import XCTest
@testable import Cursive

/// The Sky screen's photo and its sentence go by the same forecast hour: over a day that changes every hour, at every
/// minute the sun can be dragged to, a photo of cloud stands above words of cloud and never above a clear sky's.
final class PhotoFollowsSentenceTests: XCTestCase {
    func testTheyAgreeAtEveryMinute() throws {
        let lat = 37.9293, lon = -122.5776, day = Calendar.current.startOfDay(for: try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-21T20:00:00Z")))
        func f(_ low: Double, _ mid: Double, _ high: Double, _ rain: Double = 0) -> (Double, Double, Double, Double) { (low, mid, high, rain) }
        // Days that jump: all cloud together, each layer alone, fog under a clear sky, thin high cloud, rain.
        let days = [[f(0, 0, 0), f(0.9, 0.9, 0), f(0.1, 0.1, 0), f(0.8, 0.8, 0)], [f(0.9, 0, 0), f(0, 0.9, 0.3), f(0.95, 0.05, 0.1), f(0, 0, 0.9)],
                    [f(0.3, 0.75, 0.75), f(0.2, 0.1, 0.1, 0.6), f(0.6, 0.6, 0.2), f(0, 0.79, 0)]]
        var seen = Set<String>()
        for (n, kinds) in days.enumerated() {
            let hours = (0..<24).map { h in let k = kinds[h % 4]; return SkyHour(date: day + Double(h) * 3600, low: k.0, mid: k.1, high: k.2, rain: k.3, wind: 4, daylight: (7...16).contains(h)) }
            for relief in [700.0, nil] { for minute in 330...1110 {
                let t = day + Double(minute) * 60, e = Sun.altitude(at: t, lat: lat, lon: lon)
                let h = try XCTUnwrap(Sky.hour(near: t, in: hours)), light = Sky.light(h, elevation: e, summit: relief != nil)
                XCTAssertEqual(light == .night, e < -6)
                guard e >= -6 else { continue }
                let words = relief.map { SkyScreen.summitVerdict(Sky.chance(h, relief: $0), h, sunAltitude: e, morning: minute < 720, window: false, place: "it") }
                    ?? SkyScreen.openVerdict(Sky.open(h, lat: lat, lon: lon), h, sunAltitude: e, morning: minute < 720, place: "it")
                seen.insert("\(words) | \(light)")
                let cloudy = ["Overcast", "Cloudy", "Rain"].contains { words.hasPrefix($0) }
                XCTAssertEqual(cloudy, light == .overcast, "day \(n), minute \(minute), \(relief == nil ? "open" : "summit"): '\(words)' under a \(light) photo")
            } }
        }
        print("photo and sentence:\n" + seen.sorted().joined(separator: "\n"))
    }
}
