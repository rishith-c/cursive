import XCTest

/// Audit finding 5: the keyboard's own key added a line to the wish instead of asking. Type a wish on the search page, press
/// Search: the places open within 2 s with the wish at their top.
@MainActor final class GoKeyTests: XCTestCase {
    func testGoAsks() {
        let app = XCUIApplication(); app.launchArguments = FloatingBarTests.set; app.launch()
        let search = app.buttons["search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 30), "no way to search on Home"); search.tap()
        let field = app.textFields["searchField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no field")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "no keyboard")
        let wish = "A peak above the clouds"
        field.typeText(wish)
        // The software keyboard's Search key, or Return on a hardware keyboard.
        let key = app.keyboards.buttons.matching(NSPredicate(format: "label ==[c] 'search'")).firstMatch
        if key.exists, key.isHittable { key.tap() } else { field.typeText("\n") }
        let asked = app.buttons["asked"].firstMatch, shown = asked.waitForExistence(timeout: 2)
        picture("after Search")
        XCTAssertTrue(shown, "Search did not open the places within 2 s")
        XCTAssertEqual(asked.label, wish)
        XCTAssertTrue(app.buttons["resultRow"].firstMatch.waitForExistence(timeout: 10), "no places")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "the keyboard stays over the places")
    }
}
