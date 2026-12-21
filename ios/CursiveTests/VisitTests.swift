import XCTest
@testable import Cursive

/// Audit finding 8: a patch and "Been here" were earned 14 miles from the place. A visit counts only when the
/// recording comes within 200 m of it.
final class VisitTests: XCTestCase {
    let plan = Plan(placeID: "p", placeName: "East Peak", kind: .peak, lat: 37.9293, lon: -122.5776, moment: .now, momentName: "Sunrise")

    func run(_ points: [Point]) -> Run {
        Run(start: .now, name: "East Peak", samples: [Sample(t: 0, d: 0)] + points.enumerated().map { Sample(t: Double($0.offset + 1) * 5, d: 0, point: $0.element) })
    }

    func testOnlyReachingThePlaceCounts() {
        let home = Point(lat: 37.7793, lon: -122.4193)   // 14 miles away
        XCTAssertFalse(SummaryView.reached(run([home, home]), plan), "an outing at home counted")
        XCTAssertFalse(SummaryView.reached(run([]), plan), "an outing with no GPS counted")
        // 150 m short of the top counts; 300 m does not.
        XCTAssertTrue(SummaryView.reached(run([home, Point(lat: 37.9293 - 150 / 111_195, lon: -122.5776)]), plan))
        XCTAssertFalse(SummaryView.reached(run([Point(lat: 37.9293 - 300 / 111_195, lon: -122.5776)]), plan))
    }
}
