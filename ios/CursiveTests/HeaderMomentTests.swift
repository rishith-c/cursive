import XCTest
@testable import Cursive

/// Discover leftover 1: the warm sunset-clouds header sat over a midday photo. It is shown only while the sun is low
/// (civil dawn to 12° up, and back); at midday and at night the top is paper.
final class HeaderMomentTests: XCTestCase {
    let lat = 37.7793, lon = -122.4193
    func at(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

    @MainActor func testOnlyAtSunriseAndSunset() {
        // San Francisco, 21 December 2026: sunrise about 07:22, sunset about 16:55 PST.
        XCTAssertFalse(Discover.warmHeader(at: at("2026-12-21T20:00:00Z"), lat: lat, lon: lon), "midday")
        XCTAssertTrue(Discover.warmHeader(at: at("2026-12-22T00:45:00Z"), lat: lat, lon: lon), "16:45, sun low")
        XCTAssertTrue(Discover.warmHeader(at: at("2026-12-21T15:30:00Z"), lat: lat, lon: lon), "07:30, sun low")
        XCTAssertFalse(Discover.warmHeader(at: at("2026-12-22T06:00:00Z"), lat: lat, lon: lon), "22:00, night")
    }
}
