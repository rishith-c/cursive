import XCTest

/// A real drag on the Sky screen's sun path (touch input, not the -dragging flag): from noon to the left end of the
/// panel the time, the verdict and the main button follow the finger, and back to the right end reaches the evening.
@MainActor final class SunPathDragTests: XCTestCase {
    func testDragMovesTheTime() {
        let app = XCUIApplication()
        app.launchArguments = ["-open", "A peak above the clouds", "-osmfixture", "-screen", "sky", "-skyfixture", "good", "-minute", "720"]
        app.launch()
        let path = app.otherElements["Time"].firstMatch, time = app.descendants(matching: .any)["frostCaption"].firstMatch
        XCTAssertTrue(path.waitForExistence(timeout: 120), "no sun path")
        sleep(2)
        XCTAssertTrue(time.label.hasPrefix("12:00"), "starts at \(time.label)")
        let noon = path.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let left = path.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5)), right = path.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5))
        noon.press(forDuration: 0.1, thenDragTo: left, withVelocity: .slow, thenHoldForDuration: 0.3)
        sleep(1)
        let morning = time.label
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = "after drag left: \(morning)"; a.lifetime = .keepAlways; add(a)
        print("drag left: \(morning), button \(app.buttons["actionMain"].firstMatch.label)")
        XCTAssertTrue(morning.contains("AM"), "dragged left to \(morning)")
        XCTAssertNotEqual(morning, "12:00 PM")
        left.press(forDuration: 0.1, thenDragTo: right, withVelocity: .slow, thenHoldForDuration: 0.3)
        sleep(1)
        let evening = time.label, button = app.buttons["actionMain"].firstMatch
        let b = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); b.name = "after drag right: \(evening)"; b.lifetime = .keepAlways; add(b)
        print("drag right: \(evening), button \(button.label), enabled \(button.isEnabled)")
        XCTAssertTrue(evening.contains("PM"), "dragged right to \(evening)")
        // The right end of the panel is after last light: the main button says so and is off.
        XCTAssertEqual(button.label, "After last light")
        XCTAssertFalse(button.isEnabled)
    }
}
