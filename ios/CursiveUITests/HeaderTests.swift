import XCTest

/// A page under a picture (A21): a pull down lets the picture grow and leaves the page open (audit 20), and once scrolled the
/// words of the page are gone before they reach Back and the clock (audit 22): paper comes up behind the round buttons.
@MainActor final class HeaderTests: XCTestCase {
    private func place() -> (app: XCUIApplication, title: XCUIElement) {
        let app = XCUIApplication(); app.launchArguments = FloatingBarTests.peak + ["-screen", "place"]; app.launch()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 30), "no place page")
        let title = app.staticTexts["East Peak"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "the page does not say its place")
        expectation(for: NSPredicate(format: "value != 'Checking'"), evaluatedWith: app.buttons["Weather"].firstMatch); waitForExpectations(timeout: 10)
        return (app, title)
    }
    private func drag(_ app: XCUIApplication, from y: CGFloat, by points: CGFloat) {
        let a = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y))
        a.press(forDuration: 0.05, thenDragTo: a.withOffset(CGVector(dx: 0, dy: points)), withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    func testPullLeavesThePageOpen() {
        let (app, title) = place(), rest = title.frame.minY
        drag(app, from: 0.42, by: 120)
        let back = NSPredicate { _, _ in MainActor.assumeIsolated { title.exists && abs(title.frame.minY - rest) <= 1 } }
        expectation(for: back, evaluatedWith: nil); waitForExpectations(timeout: 5)
        picture("after a pull")
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.isHittable, "a pull of 120 closed the page")
    }

    /// At the largest text, where the page is long enough for its title to go all the way up.
    func testWordsAreGoneBeforeBack() {
        let app = XCUIApplication(); app.launchArguments = FloatingBarTests.peak + ["-screen", "place"] + LayoutTests.largest; app.launch()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 30), "no place page")
        let back = app.buttons["Back"].firstMatch, save = app.buttons.matching(NSPredicate(format: "label IN {'Save', 'Saved'}")).firstMatch
        for i in 1...6 {
            drag(app, from: 0.7, by: -120)
            XCTAssertTrue(back.isHittable, "step \(i): Back is covered")
            // The strip between the two round buttons, at the height of their upper half.
            let strip = CGRect(x: back.frame.maxX + 8, y: back.frame.minY, width: save.frame.minX - back.frame.maxX - 16, height: 22)
            let d = Drawn(app, "scrolled \(i)", in: self), title = app.staticTexts["East Peak"].firstMatch
            // Once the page's first words have come up to the buttons.
            if !title.exists || title.frame.minY < back.frame.maxY { XCTAssertGreaterThanOrEqual(d.paper(strip, within: 14), 0.98, "step \(i): words show beside Back") }
        }
        let title = app.staticTexts["East Peak"].firstMatch
        XCTAssertTrue(!title.exists || title.frame.maxY < back.frame.maxY, "the page did not scroll far enough to tell")
    }
}
