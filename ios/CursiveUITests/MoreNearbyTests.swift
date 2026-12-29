import XCTest

/// Under Home's photo cards: the places with no photograph of their own are one quiet line that leads to the map, not a list to
/// read (tidied 2026-12-28), and no card promises what is not built.
@MainActor final class MoreNearbyTests: XCTestCase {
    func testOneLineToTheMap() {
        let app = XCUIApplication()
        // Three places without a photo that do not make the cards.
        app.launchArguments = FloatingBarTests.home + ["-more"]; app.launch()
        XCTAssertTrue(app.buttons["morning"].firstMatch.waitForExistence(timeout: 30))
        let line = app.buttons["moreOnMap"].firstMatch, bar = FloatingBarTests.frame(app)
        for _ in 0..<12 where !line.exists || line.frame.maxY > bar.minY - 24 { app.swipeUp() }
        picture("more on the map")
        XCTAssertTrue(line.exists, "no line for the places without a photo")
        XCTAssertFalse(app.descendants(matching: .any).containing(NSPredicate(format: "label CONTAINS[c] 'scout' OR label CONTAINS[c] 'membership'")).firstMatch.exists)
        XCTAssertNotNil(line.label.range(of: #"^[1-9][0-9]* more on the map$"#, options: .regularExpression), line.label)
        XCTAssertGreaterThanOrEqual(line.frame.height, 43.9); XCTAssertLessThanOrEqual(line.frame.maxY, bar.minY - 24, "the last line sits under the bar")
        line.tap()
        XCTAssertTrue(app.buttons["chosen"].firstMatch.waitForExistence(timeout: 20), "no map"); picture("the map")
        XCTAssertTrue(app.descendants(matching: .any)["pin"].firstMatch.exists, "no places on the map")
    }
}
