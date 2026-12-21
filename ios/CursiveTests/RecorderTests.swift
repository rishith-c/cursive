import XCTest
@testable import Cursive

/// Audit finding 12: one reading far away froze the recorded distance, since every later step was measured from
/// the old place and looked faster than anyone moves.
final class RecorderTests: XCTestCase {
    func testDistanceGoesOnAfterAJump() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var r = Recorder(start: start)
        let a = Point(lat: 37.7793, lon: -122.4193)
        XCTAssertTrue(r.add(Fix(time: start, point: a, accuracy: 5)))
        // B: 18 km north, one second later.
        let b = Point(lat: a.lat + 18_000 / 111_195, lon: a.lon)
        XCTAssertFalse(r.add(Fix(time: start + 1, point: b, accuracy: 5)), "the jump itself counted")
        // Then 20 walking readings from B, 5.6 m every 4 s (1.4 m/s) going north.
        let step = 5.6
        for k in 1...20 {
            r.add(Fix(time: start + 1 + Double(k) * 4, point: Point(lat: b.lat + Double(k) * step / 111_195, lon: b.lon), accuracy: 5))
        }
        let walked = 20 * step
        XCTAssertEqual(r.distance, walked, accuracy: walked * 0.05, "distance \(r.distance) m after walking \(walked) m")
    }

    func testOneWildReadingIsIgnored() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var r = Recorder(start: start)
        let a = Point(lat: 37.7793, lon: -122.4193)
        r.add(Fix(time: start, point: a, accuracy: 5))
        for k in 1...10 {
            // One reading 18 km off in the middle of a steady walk.
            let p = k == 5 ? Point(lat: a.lat + 0.162, lon: a.lon) : Point(lat: a.lat + Double(k) * 5.6 / 111_195, lon: a.lon)
            r.add(Fix(time: start + Double(k) * 4, point: p, accuracy: 5))
        }
        XCTAssertEqual(r.distance, 56, accuracy: 56 * 0.05, "the wild reading changed the distance")
    }
}
