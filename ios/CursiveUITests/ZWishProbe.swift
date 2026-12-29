import XCTest

/// Not a check: prints which ideas the search page offers where the simulator stands, with live places (TEST_RUNNER_PROBE=1).
@MainActor final class ZWishProbe: XCTestCase {
    func testWishes() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PROBE"] == "1")
        let app = XCUIApplication(); app.launchArguments = ["-doorless", "-noaccount", "-pro"]; app.launch()
        XCTAssertTrue(app.buttons["morning"].firstMatch.waitForExistence(timeout: 60), "Home never filled"); picture("Home")
        app.buttons["search"].firstMatch.tap()
        let ideas = app.buttons.matching(identifier: "idea")
        XCTAssertTrue(ideas.firstMatch.waitForExistence(timeout: 10), "no ideas")
        // The land around is read after the places: up to three wishes and something to do.
        _ = ideas.element(boundBy: 3).waitForExistence(timeout: 10)
        print("WISHES " + ideas.allElementsBoundByIndex.map(\.label).joined(separator: " | ")); picture("ideas")
    }
}
