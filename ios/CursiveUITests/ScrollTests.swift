import XCTest

/// Scrolling a page whose picture melts into paper must not hitch: the melt is drawn once and then only moved. Reports the
/// system's scroll hitch-time ratio for the place page; on the simulator the number is only a comparison with the last run.
@MainActor final class ScrollTests: XCTestCase {
    func testPlacePageScrollHitches() {
        let app = XCUIApplication(); app.launchArguments = FloatingBarTests.peak + ["-screen", "place"]; app.launch()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 30))
        // The forecast is in, so the page no longer grows under the finger.
        let sky = app.buttons["Weather"].firstMatch
        expectation(for: NSPredicate(format: "value != 'Checking'"), evaluatedWith: sky); waitForExpectations(timeout: 10)
        let options = XCTMeasureOptions(); options.iterationCount = 2
        measure(metrics: [XCTOSSignpostMetric.scrollingAndDecelerationMetric], options: options) {
            for (from, by) in [(0.75, -500.0), (0.3, 500)] {
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: from))
                start.press(forDuration: 0.01, thenDragTo: start.withOffset(CGVector(dx: 0, dy: by)), withVelocity: .fast, thenHoldForDuration: 0)
            }
        }
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.isHittable, "the scrolling closed the page")
    }
}
