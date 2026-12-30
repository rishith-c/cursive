import XCTest
@testable import Cursive

/// Workouts from before: whatever recorded them, they come in, and Cursive's own do not come in a second time.
final class ImportTests: XCTestCase {
    private let day = Date(timeIntervalSince1970: 1_800_000_000)
    private func past(_ source: String, after hours: Double = 0) -> Past {
        var p = Past(id: UUID(), start: day + hours * 3600, end: day + hours * 3600 + 1800, moving: 1800)
        p.metres = 5000; p.heart = 150; p.source = source
        return p
    }

    /// Apple names its source after the owner's device: that name is not kept.
    func testWhoRecordedIt() {
        XCTAssertEqual(Past.source(app: "Sam’s Watch", bundle: "com.apple.health.5E1A", device: "Watch7,5"), "Apple Health")
        XCTAssertEqual(Past.source(app: "Sam’s iPhone", bundle: "com.apple.Fitness", device: "iPhone18,1"), "iPhone")
        XCTAssertEqual(Past.source(app: "Connect", bundle: "com.garmin.connect.mobile", device: nil), "Garmin")
        XCTAssertEqual(Past.source(app: "", bundle: "com.example", device: nil), "Apple Health")
    }
    func testWhateverRecordedItComesIn() {
        let found = [past("Apple Health"), past("Garmin", after: 5), past("", after: 10)]
        XCTAssertEqual(Set(Intake(found, here: [], deleted: []).new.map(\.source)), ["Apple Health", "Garmin"], "Cursive's own came in again, or one was left out")
        XCTAssertEqual(Intake([found[0]], here: [past("")], deleted: []).new, [], "recorded here at the same time")
    }
}
