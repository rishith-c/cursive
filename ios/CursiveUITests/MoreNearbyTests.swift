import XCTest

/// Under Discover's photo cards: the best places with no photograph of their own, as plain rows (name, then what and how
/// far), at most eight, with no picture and no grey box; a tap opens the place. No card promises what is not built.
@MainActor final class MoreNearbyTests: XCTestCase {
    func testPlainRowsUnderTheCards() {
        let app = XCUIApplication()
        // Our fixture, not the live server: three places without a photo that do not make the cards.
        app.launchArguments = ["-osmfixture", "-more"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Today's gem"].firstMatch.waitForExistence(timeout: 120))
        XCTAssertFalse(app.descendants(matching: .any).containing(NSPredicate(format: "label CONTAINS[c] 'scout' OR label CONTAINS 'with Pro'")).firstMatch.exists)
        let heading = app.staticTexts["More nearby"].firstMatch, bar = app.otherElements["tabBar"].firstMatch.frame
        XCTAssertTrue(heading.waitForExistence(timeout: 30), "no plain rows")
        for _ in 0..<12 where heading.frame.maxY > bar.minY - 260 { app.swipeUp(velocity: .slow) }
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = "more nearby"; a.lifetime = .keepAlways; add(a)
        let rows = app.buttons.matching(identifier: "moreRow").allElementsBoundByIndex
        XCTAssertTrue((1...8).contains(rows.count), "\(rows.count) rows")
        for r in rows {
            XCTAssertEqual(r.images.count, 0, "\(r.label) shows a picture")
            XCTAssertGreaterThanOrEqual(r.frame.height, 43.9, r.label)
            XCTAssertNotNil(r.label.range(of: #"[A-Z][a-z]+ · [0-9.]+ (mi|km)"#, options: .regularExpression), r.label)
        }
        app.swipeUp(velocity: .fast); app.swipeUp(velocity: .fast); sleep(1)
        let b = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); b.name = "more nearby end"; b.lifetime = .keepAlways; add(b)
        let row = rows.last { $0.isHittable && $0.frame.maxY < bar.minY }!, name = String(row.label.prefix { $0 != "," })
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Plan it"].firstMatch.waitForExistence(timeout: 20), "\(name) did not open")
        let c = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); c.name = "place without a photo"; c.lifetime = .keepAlways; add(c)
    }
}
