import XCTest
@testable import Cursive

/// The zones the summary draws: by the age alone, or by the age and the resting heart rate where Health has it.
final class HeartZonesTests: XCTestCase {
    func testZonesOfTheHeart() {
        XCTAssertEqual(HeartZones(age: 30)?.starts, [94, 112, 131, 150, 168])
        XCTAssertEqual(HeartZones(age: 30, resting: 60)?.starts, [124, 136, 149, 162, 174])
        XCTAssertNil(HeartZones(age: nil), "a zone was guessed without an age"); XCTAssertNil(HeartZones(age: 3))
    }
    /// A second counts in the highest zone it reaches, and below the first in none.
    func testTheTimeInEachZone() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000), zones = try XCTUnwrap(HeartZones(age: 30, resting: 60))
        var r = Recorder(start: start, kind: .run)
        for (t, rate) in [(10, 110.0), (30, 130), (60, 165), (70, 190)] { r.heart = rate; r.tick(at: start + Double(t)) }
        r.finish(at: start + 70)
        XCTAssertEqual(Run(id: UUID(), start: start, mode: "run", name: "Run", target: nil, r).zones(zones.starts), [20, 0, 0, 30, 10])
    }
}
