import XCTest

/// Mario's find, 2026-12-25: a tap on the ask while the first places were still coming brought no keyboard, because the field
/// was swapped when they came. The search page keeps its field, its words and the keyboard while Home fills behind it.
@MainActor final class KeyboardStaysTests: XCTestCase {
    func testKeyboardStaysWhenPlacesCome() {
        let app = XCUIApplication()
        // The first start: nothing is kept, and the places come after 8 s.
        app.launchArguments = FloatingBarTests.home + ["-fresh", "-slowfeed"]; app.launch()
        let search = app.buttons["search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "Home waits for its places before it can be searched")
        search.tap()
        let field = app.textFields["searchField"].firstMatch, keyboard = app.keyboards.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no field")
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "no keyboard")
        field.typeText("east")
        XCTAssertFalse(keyboard.waitForNonExistence(timeout: 10), "the keyboard went away when the places came")
        XCTAssertEqual(field.value as? String, "east", "what was typed is gone")
        field.typeText(" peak")
        XCTAssertEqual(field.value as? String, "east peak", "the field no longer takes words"); picture("still typing")
        app.buttons["cancelSearch"].firstMatch.tap()
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "the keyboard stays over Home")
        for _ in 0..<6 where !app.buttons["nearby"].firstMatch.exists { app.swipeUp() }
        XCTAssertTrue(app.buttons["nearby"].firstMatch.exists, "the places never came")
    }
}
