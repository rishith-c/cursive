import XCTest

/// The cases on Home: the next one peeks, each settles in the middle, a tap swings the lid and the place comes, Back leaves
/// the same case in the middle, and a second tap while the lid opens shuts it again.
@MainActor final class CaseTests: XCTestCase {
    private func open(_ args: [String] = [], _ mode: String = "near") -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = FloatingBarTests.set + ["-mornings", mode, "-clock", "16:00"] + args; app.launch()
        XCTAssertTrue(app.buttons["morning"].firstMatch.waitForExistence(timeout: 30), "no morning on Home"); sleep(3); return app
    }
    private func keep(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }

    func testSwipeOpenAndBack() {
        let app = open(), window = app.windows.firstMatch.frame, morning = app.buttons["morning"].firstMatch
        let cases = app.buttons.matching(identifier: "case")
        /// The cases from left to right, whatever order the tree has them in.
        func at(_ i: Int) -> XCUIElement { cases.allElementsBoundByIndex.sorted { $0.frame.minX < $1.frame.minX }[i] }
        func middle() -> XCUIElement { cases.allElementsBoundByIndex.min { abs($0.frame.midX - window.midX) < abs($1.frame.midX - window.midX) }! }
        XCTAssertEqual(middle().frame.midX, window.midX, accuracy: 2); keep("row")
        XCTAssertLessThan(cases.allElementsBoundByIndex.map(\.frame.minX).filter { $0 > window.midX }.min() ?? 999, window.maxX - 8, "the next case does not peek")
        XCTAssertLessThan(middle().frame.maxY, morning.frame.minY, "the case runs into the words")
        let first = morning.label
        middle().swipeLeft(); sleep(2)
        let second = morning.label
        XCTAssertNotEqual(second, first, "a swipe did not bring the next case")
        XCTAssertEqual(middle().frame.midX, window.midX, accuracy: 2, "the case did not settle in the middle"); keep("second")
        middle().tap()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 8), "a tap on the case did not open the place"); sleep(1); keep("place")
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(morning.waitForExistence(timeout: 5)); sleep(2); keep("back")
        XCTAssertEqual(morning.label, second, "Back lost the case")
        morning.tap()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 8), "the words do not open the place")
    }

    /// Where the best morning is not the first day's, its case stands in the middle from the start, as the words say.
    func testTheRowStartsOnTheBest() {
        let app = open([], "later"), window = app.windows.firstMatch.frame, morning = app.buttons["morning"].firstMatch
        XCTAssertTrue(morning.label.hasPrefix("Mount Diablo"), morning.label); keep("starts on the best")
        // The one in the middle, not the first of that name: a place can stand on two days.
        func middle() -> XCUIElement { app.buttons.matching(identifier: "case").allElementsBoundByIndex.min { abs($0.frame.midX - window.midX) < abs($1.frame.midX - window.midX) }! }
        XCTAssertTrue(middle().label.hasPrefix("Mount Diablo"), "another case stands over the words: \(middle().label)")
        XCTAssertEqual(middle().frame.midX, window.midX, accuracy: 2)
        // A day touched brings its case.
        app.buttons.matching(identifier: "day").firstMatch.tap(); sleep(2); keep("a day touched")
        XCTAssertFalse(morning.label.hasPrefix("Mount Diablo"), "the day touched did not come")
        XCTAssertTrue(middle().label.hasPrefix(String(morning.label.prefix(8))), "the case did not follow the day: \(middle().label)")
        XCTAssertEqual(middle().frame.midX, window.midX, accuracy: 2)
    }

    func testOpeningCanBeTakenBack() {
        let app = open(["-slowcase"]), morning = app.buttons["morning"].firstMatch
        morning.tap(); sleep(1); keep("open"); morning.tap(); sleep(6)
        XCTAssertFalse(app.buttons["Plan it"].firstMatch.exists, "the place opened after the case was shut again"); keep("taken back")
    }
}
