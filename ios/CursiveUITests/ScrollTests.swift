import XCTest

/// Scrolling a page with a frosted hero (PhotoFrostFade) must not hitch: the frost is a cached bitmap, not a live blur.
/// Reports the system's scroll hitch-time ratio for the place page.
@MainActor final class ScrollTests: XCTestCase {
    func testPlacePageScrollHitches() {
        let app = XCUIApplication()
        app.launchArguments = ["-open", "A peak above the clouds", "-osmfixture", "-screen", "place"]
        app.launch()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 120))
        sleep(3)
        let options = XCTMeasureOptions(); options.iterationCount = 3
        measure(metrics: [XCTOSSignpostMetric.scrollingAndDecelerationMetric], options: options) {
            let start = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.75))
            start.press(forDuration: 0.01, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -500)), withVelocity: .fast, thenHoldForDuration: 0)
            sleep(1)
            let back = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.3))
            back.press(forDuration: 0.01, thenDragTo: back.withOffset(CGVector(dx: 0, dy: 500)), withVelocity: .fast, thenHoldForDuration: 0)
            sleep(1)
        }
    }
}
