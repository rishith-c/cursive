import XCTest

/// A real drag on the sun's path (touch, not the -dragging switch): from noon to its left end the hour, the words and the button
/// follow the finger, and to its right end they reach the evening.
@MainActor final class SunPathDragTests: XCTestCase {
    func testDragMovesTheTime() {
        let app = XCUIApplication(); app.launchArguments = FloatingBarTests.peak + ["-screen", "sky", "-minute", "720"]; app.launch()
        let path = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Time'")).firstMatch
        let time = app.staticTexts["frostCaption"].firstMatch, button = app.buttons["actionMain"].firstMatch
        XCTAssertTrue(path.waitForExistence(timeout: 30), "no sun path")
        expectation(for: NSPredicate(format: "label BEGINSWITH '12:00'"), evaluatedWith: time); waitForExpectations(timeout: 15)
        XCTAssertEqual(button.label, "Use this time"); XCTAssertTrue(button.isEnabled)
        let noon = path.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        let left = path.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.4)), right = path.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.4))
        noon.press(forDuration: 0.1, thenDragTo: left, withVelocity: .slow, thenHoldForDuration: 0.3)
        expectation(for: NSPredicate(format: "label ENDSWITH 'AM'"), evaluatedWith: time); waitForExpectations(timeout: 5)
        picture("dragged left")
        XCTAssertTrue((path.value as? String ?? "").hasPrefix(time.label), "VoiceOver hears another hour: \(path.value ?? "")")
        left.press(forDuration: 0.1, thenDragTo: right, withVelocity: .slow, thenHoldForDuration: 0.3)
        expectation(for: NSPredicate(format: "label ENDSWITH 'PM'"), evaluatedWith: time); waitForExpectations(timeout: 5)
        picture("dragged right")
        // Its right end is after the last light: the button says so and is off.
        XCTAssertEqual(button.label, "After last light"); XCTAssertFalse(button.isEnabled)
    }
}
