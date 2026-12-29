import XCTest

/// Audit 10: the land was a tile about 107 by 47 in the middle of the screen, with the page's beige around it. The 3D model on
/// the ticket is gone (2026-12-28); the land now stands in two places, and in both it runs from edge to edge: at the top of the
/// light of the day, where Apple's pictures of it can take its place, and over the whole screen from a page with a route.
/// How the land is drawn is not checked here: its heights and pictures come from the network.
@MainActor final class ExplorerTests: XCTestCase {
    func testTheLandOnTheLightOfTheDay() {
        let app = XCUIApplication(); app.launchArguments = FloatingBarTests.peak + ["-screen", "sky", "-minute", "720"]; app.launch()
        let land = app.descendants(matching: .any)["dayLand"].firstMatch, world = app.descendants(matching: .any)["world"].firstMatch, real = app.buttons["realLand"].firstMatch
        XCTAssertTrue(land.waitForExistence(timeout: 30), "no land on the page")
        XCTAssertTrue(real.waitForExistence(timeout: 10), "no way to the real land at noon")
        fills(land, app, high: 0.45)
        real.tap()
        XCTAssertTrue(world.waitForExistence(timeout: 10), "the real land did not come")
        expectation(for: NSPredicate(format: "selected == true"), evaluatedWith: real); waitForExpectations(timeout: 5)
        fills(world, app, high: 0.45); picture("the real land")
        real.tap()
        XCTAssertTrue(land.waitForExistence(timeout: 10), "the light of the day did not come back")
        XCTAssertTrue(world.waitForNonExistence(timeout: 5))
    }

    func testTheWholeMap() {
        let app = XCUIApplication(); app.launchArguments = FloatingBarTests.set + ["-outing", "run"]; app.launch()
        let open = app.buttons["wholeMap"].firstMatch, close = app.buttons["Close"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 30), "no way to the whole map")
        XCTAssertGreaterThanOrEqual(min(open.frame.width, open.frame.height), 43.9)
        open.tap()
        XCTAssertTrue(close.waitForExistence(timeout: 10), "the whole map did not open")
        fills(app.descendants(matching: .any)["world"].firstMatch, app, high: 0.98); picture("the whole map")
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5), "the whole map did not close")
        XCTAssertTrue(open.waitForExistence(timeout: 5))
    }

    private func fills(_ land: XCUIElement, _ app: XCUIApplication, high: CGFloat) {
        let f = land.frame, screen = app.windows.firstMatch.frame
        XCTAssertLessThanOrEqual(f.minX, 1); XCTAssertGreaterThanOrEqual(f.maxX, screen.maxX - 1, "it does not reach the edges: \(f)")
        XCTAssertLessThanOrEqual(f.minY, 1, "it does not reach the top: \(f)"); XCTAssertGreaterThanOrEqual(f.height, screen.height * high, "a postage stamp: \(f)")
    }
}
