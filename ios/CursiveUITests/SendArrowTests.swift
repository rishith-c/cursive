import XCTest

/// Audit finding 32: the arrow that sends a wish reported a 16 x 13 pt frame and a tap beside it missed. It is a
/// 44 pt square, and a tap 21 pt from its centre sends the wish.
@MainActor final class SendArrowTests: XCTestCase {
    func testArrowIsA44Target() {
        let app = XCUIApplication()
        app.launch()
        let field = app.descendants(matching: .any)["field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 120), "no wish field on Discover")
        field.tap()
        let wish = "A peak above the clouds"
        app.typeText(wish)
        let send = app.buttons["send"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 5), "no send arrow")
        XCTAssertGreaterThanOrEqual(send.frame.width, 44); XCTAssertGreaterThanOrEqual(send.frame.height, 44)
        // 15 left and 15 up of the centre: 21 pt away, inside the 44 square.
        send.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: -15, dy: -15)).tap()
        XCTAssertTrue(app.staticTexts.matching(identifier: "frostCaption").matching(NSPredicate(format: "label == %@", wish)).firstMatch.waitForExistence(timeout: 2), "a tap 21 pt from the arrow's centre did not send the wish")
    }
}

/// The rest of audit finding 32: "Map", "Filters", the Filters rows and "Go Pro" report frames of 44 pt or more.
@MainActor final class SmallTargetTests: XCTestCase {
    func check(_ e: XCUIElement, _ name: String) {
        XCTAssertTrue(e.waitForExistence(timeout: 120), "no \(name)")
        print("target \(name): \(e.frame)")
        XCTAssertGreaterThanOrEqual(e.frame.width, 44, "\(name) is narrower than 44 pt")
        XCTAssertGreaterThanOrEqual(e.frame.height, 44, "\(name) is shorter than 44 pt")
    }

    func testDiscoverTargets() {
        let app = XCUIApplication()
        app.launch()
        check(app.buttons["Map"].firstMatch, "Map")
        check(app.buttons["Filters"].firstMatch, "Filters")
        app.buttons["Filters"].firstMatch.tap()
        // Each row is one element carrying the switch's value; no smaller system switch inside it.
        let rows = app.toggles
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5), "no Filters rows")
        sleep(2)
        XCTAssertEqual(rows.count, 5, "Filters has five rows")
        XCTAssertEqual(app.switches.count, 0, "a system switch reports its own small frame")
        for (i, r) in rows.allElementsBoundByIndex.enumerated() { check(r, "Filters row \(i + 1)") }
        let first = rows.firstMatch, was = first.value as? String
        first.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
        sleep(1)
        XCTAssertNotEqual(first.value as? String, was, "a tap on the row's words did not switch it")
        // Put it back, so the feed of the next test is not filtered.
        first.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
        sleep(1)
        XCTAssertEqual(first.value as? String, was, "a second tap did not switch it back")
    }

    func testGoPro() {
        let app = XCUIApplication()
        app.launchArguments = ["-notpro"]
        app.launch()
        let you = app.buttons["You"].firstMatch
        XCTAssertTrue(you.waitForExistence(timeout: 120), "no You tab")
        you.tap()
        let go = app.buttons["Go Pro"].firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 10), "no Go Pro on You")
        for _ in 0..<6 where !go.isHittable { app.swipeUp() }
        check(go, "Go Pro")
    }
}
