import XCTest

/// Moving through a finished outing with real touches. The outing is made up; the land needs the network once.
@MainActor final class ReplayTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }
    private var app: XCUIApplication!
    private var land: XCUIElement { app.descendants(matching: .any)["land"].firstMatch }
    private var line: XCUIElement { app.descendants(matching: .any)["heightLine"].firstMatch }
    private var spot: String { app.staticTexts["spot"].firstMatch.label }
    private func at(_ x: Double, _ y: Double) -> XCUICoordinate { land.coordinate(withNormalizedOffset: .init(dx: x, dy: y)) }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func open(_ outing: String = "dawn", _ more: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-outing", outing, "-clock", "9:10", "-photofixture"] + more
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Your route on the land'")).firstMatch.waitForExistence(timeout: 60), "no land")
        sleep(1)
    }
    private func slide(to x: Double, from: Double = 0.5) {
        line.coordinate(withNormalizedOffset: .init(dx: from, dy: 0.5)).press(forDuration: 0.05, thenDragTo: line.coordinate(withNormalizedOffset: .init(dx: x, dy: 0.5)))
    }

    /// The height line and the route move the same place; letting go keeps it; the far end is the whole outing again.
    func testSlide() {
        open()
        let end = spot
        slide(to: 0.3); sleep(2)
        let there = spot
        XCTAssertNotEqual(there, end); XCTAssertEqual(land.value as? String, there)
        sleep(2); XCTAssertEqual(spot, there, "letting go lost the place"); shot("on the way")
        // On the land itself, from the marker, which is in the middle of the view.
        at(0.49, 0.57).press(forDuration: 0.05, thenDragTo: at(0.56, 0.44)); sleep(2)
        let further = spot
        XCTAssertNotEqual(further, there, "the finger on the route did nothing"); shot("along the route")
        slide(to: 1, from: 0.6); sleep(2)
        XCTAssertEqual(spot, end); shot("whole")
    }
}
