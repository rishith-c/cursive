import XCTest

/// A place reached: its stamp is printed, postmarked by a hold, turned over and put in the book, whose three looks hold
/// the same stamps.
@MainActor final class StampTests: XCTestCase {
    private func keep(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    /// `TEST_RUNNER_STAMP_PHOTOS`: a folder of real photos, only for looking at.
    private var photos: [String] { ProcessInfo.processInfo.environment["STAMP_PHOTOS"].map { ["-stampphotos", $0] } ?? [] }

    func testStampToBook() {
        let app = XCUIApplication(); app.launchArguments = ["-outing", "stamp", "-places", "15"] + photos; app.launch()
        let printing = app.descendants(matching: .any)["printing"].firstMatch, mark = app.buttons["postmark"].firstMatch, put = app.buttons["Put it in my book"].firstMatch
        XCTAssertTrue(printing.waitForExistence(timeout: 20), "nothing is printed")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)).tap()
        XCTAssertTrue(mark.waitForExistence(timeout: 4), "a tap did not finish the printing")
        XCTAssertFalse(put.exists && put.isEnabled, "it goes in the book before it is postmarked")
        mark.tap(); sleep(1)
        XCTAssertTrue(mark.exists, "a tap postmarked it"); keep("tapped")
        mark.press(forDuration: 1.2)
        XCTAssertTrue(put.waitForExistence(timeout: 5)); XCTAssertTrue(app.switches["Hide place name"].firstMatch.exists); sleep(1); keep("postmarked")
        XCTAssertTrue(app.buttons["Share to Stories"].firstMatch.waitForExistence(timeout: 10), "no card to share")
        let at = app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.35))
        at.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.35)), withVelocity: 500, thenHoldForDuration: 0.05)
        let back = app.descendants(matching: .any)["Back of the stamp"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5), "it does not turn over"); sleep(1); keep("back")
        XCTAssertTrue((back.value as? String)?.contains("Distance") == true)
        put.tap()
        XCTAssertTrue(app.staticTexts["Your book"].firstMatch.waitForExistence(timeout: 10)); sleep(2); keep("book")
    }

    func testThreeLooksHoldTheSameStamps() {
        let app = XCUIApplication(); app.launchArguments = ["-outing", "book", "-places", "15"] + photos; app.launch()
        let stamps = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'stamp '"))
        XCTAssertTrue(stamps.firstMatch.waitForExistence(timeout: 20)); sleep(3)
        let screen = app.windows.firstMatch.frame
        for look in ["Grid", "Colour", "Year"] {
            app.buttons[look].firstMatch.tap(); sleep(2); keep(look)
            XCTAssertEqual(stamps.count, 15, look)
            for s in stamps.allElementsBoundByIndex { XCTAssertGreaterThanOrEqual(s.frame.minX, 0, look); XCTAssertLessThanOrEqual(s.frame.maxX, screen.width, look) }
        }
        // Another look asked for in the middle of the flight.
        app.buttons["Colour"].firstMatch.tap(); app.buttons["Grid"].firstMatch.tap(); app.buttons["Year"].firstMatch.tap(); app.buttons["Grid"].firstMatch.tap(); sleep(2)
        XCTAssertEqual(stamps.count, 15); keep("after switching")
        stamps.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Been here'")).firstMatch.waitForExistence(timeout: 10), "a stamp does not open its place"); keep("place")
    }

    /// In the whole app, not the fixture: a stamp on its way opens the book by itself on the You tab, once.
    func testArrivingOpensTheBookOnYou() {
        let app = XCUIApplication(); app.launchArguments = ["-places", "3", "-arriving", "seed0"] + photos; app.launch()
        app.buttons["You"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Your book"].firstMatch.waitForExistence(timeout: 10), "the book did not open")
        XCTAssertTrue(app.buttons["Grid"].firstMatch.waitForExistence(timeout: 5)); sleep(3); keep("arrived")
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Your book"].firstMatch.waitForExistence(timeout: 5), "Back is not the You tab"); sleep(1); keep("you")
        app.buttons["Your book"].firstMatch.tap(); XCTAssertTrue(app.buttons["Back"].firstMatch.waitForExistence(timeout: 5))
    }

    func testEmptyBook() {
        let app = XCUIApplication(); app.launchArguments = ["-outing", "book", "-places", "0"]; app.launch()
        XCTAssertTrue(app.buttons["Find a place"].firstMatch.waitForExistence(timeout: 20)); XCTAssertFalse(app.buttons["Grid"].exists)
    }

    func testLargestText() {
        for page in ["stamp", "book"] {
            let app = XCUIApplication()
            app.launchArguments = ["-outing", page, "-places", "15", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] + photos; app.launch()
            if page == "stamp" {
                let mark = app.buttons["postmark"].firstMatch
                XCTAssertTrue(app.descendants(matching: .any)["printing"].firstMatch.waitForExistence(timeout: 20)); keep("largest printing")
                XCTAssertTrue(mark.waitForExistence(timeout: 20)); sleep(1); keep("largest before"); XCTAssertTrue(mark.isHittable)
                mark.press(forDuration: 1.2); sleep(2); keep("largest after"); XCTAssertTrue(app.buttons["Put it in my book"].firstMatch.isHittable)
            } else {
                XCTAssertTrue(app.buttons["Grid"].firstMatch.waitForExistence(timeout: 20)); sleep(3); keep("largest grid")
                app.buttons["Colour"].firstMatch.tap(); sleep(2); keep("largest colour"); app.buttons["Year"].firstMatch.tap(); sleep(2); keep("largest year")
            }
        }
    }
}
