import XCTest

/// Audit 27: the You tab leads to your places, your week, your badges and to Settings, and Settings to the membership, which
/// has Restore and, for someone without one, the prices. Nothing names the dial that was cut, a trial or "Pro".
@MainActor final class YouTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    /// Opens the You tab with so many places saved and visited, in a store that is thrown away.
    private func open(_ places: Int, _ member: String = "-pro") -> XCUIApplication {
        let app = Trip.open(Trip.places + [member, "-places", "\(places)", "-tab", "You"])
        XCTAssertTrue(app.buttons["Saved"].firstMatch.waitForExistence(timeout: 60), "the You tab did not open")
        return app
    }
    private func back(_ app: XCUIApplication) { app.buttons["Back"].firstMatch.tap() }
    /// Words that are gone from the app.
    private func gone(_ app: XCUIApplication, _ page: String) {
        let old = app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES[c] %@ OR label MATCHES %@", ".*\\b(dial|trial)\\b.*", ".*\\bPro\\b.*")).firstMatch
        XCTAssertFalse(old.exists, "\(page) still says a word that is gone")
    }

    func testSignsOpenTheirPages() {
        let app = open(0)
        for (sign, title) in [("Saved", "Places"), ("Friends", "Friends"), ("Settings", "Settings")] {
            let b = app.buttons[sign].firstMatch
            XCTAssertTrue(b.waitForExistence(timeout: 10), "no \(sign)"); XCTAssertGreaterThanOrEqual(min(b.frame.width, b.frame.height), 43.99, sign)
            b.tap()
            XCTAssertTrue(app.buttons["Back"].firstMatch.waitForExistence(timeout: 10), "\(sign) did not open")
            XCTAssertTrue(app.staticTexts[title].firstMatch.waitForExistence(timeout: 5), "\(sign) has no \(title)"); shot(sign)
            back(app)
        }
        // The ring opens the week, the heading the badges.
        let goal = app.buttons["goal"].firstMatch
        XCTAssertTrue(goal.waitForExistence(timeout: 5)); goal.tap()
        XCTAssertTrue(OutingTests.any(app, "week").waitForExistence(timeout: 5), "the ring does not open the week"); back(app)
        let badges = OutingTests.any(app, "badges")
        XCTAssertTrue(badges.waitForExistence(timeout: 5)); OutingTests.tap(badges, in: app)
        XCTAssertTrue(app.buttons["Back"].firstMatch.waitForExistence(timeout: 5), "the badges do not open"); XCTAssertTrue(app.staticTexts["Badges"].firstMatch.exists)
    }

    func testSettingsLeadToTheMembership() {
        let app = open(0, "-notpro")
        app.buttons["Settings"].firstMatch.tap()
        let row = app.buttons["membershipRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "no Membership")
        for name in ["Privacy", "Terms"] { XCTAssertTrue(app.buttons[name].firstMatch.exists, "no \(name)") }
        for name in ["Auto-pause", "Spoken cues"] { XCTAssertTrue(app.switches[name].firstMatch.exists, "no \(name)") }
        gone(app, "Settings")
        row.tap()
        let prices = app.buttons["See prices"].firstMatch
        XCTAssertTrue(prices.waitForExistence(timeout: 10), "without a membership there is no way to the prices"); shot("Membership")
        XCTAssertTrue(app.staticTexts["You have no membership."].firstMatch.exists)
        XCTAssertTrue(app.buttons["Restore purchases"].firstMatch.exists, "no Restore"); gone(app, "Membership")
        prices.tap()
        XCTAssertTrue(OutingTests.any(app, "prices").waitForExistence(timeout: 10), "the prices did not open"); gone(app, "the prices")
        app.buttons["notNow"].firstMatch.tap()
        XCTAssertTrue(Trip.until(prices, "isHittable == true"), "the prices do not close"); back(app)
        XCTAssertTrue(row.waitForExistence(timeout: 5)); back(app)
        XCTAssertTrue(app.buttons["Saved"].firstMatch.waitForExistence(timeout: 5))
    }

    /// The stamps stand on the page once there are some, and lead to the book.
    func testStampsLeadToTheBook() {
        XCTAssertFalse(open(0).buttons["yourBook"].exists, "an empty book")
        let app = open(8), book = app.buttons["yourBook"].firstMatch
        XCTAssertTrue(book.waitForExistence(timeout: 10)); OutingTests.tap(book, in: app)
        let stamps = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'stamp '"))
        XCTAssertTrue(stamps.firstMatch.waitForExistence(timeout: 10)); sleep(2); XCTAssertEqual(stamps.count, 8); shot("book")
    }

    /// Without a place each half says how it fills.
    func testNoPlacesYet() {
        let app = open(0)
        app.buttons["Saved"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Places you save appear here."].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Been there"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Places you have been appear here."].firstMatch.waitForExistence(timeout: 5))
    }

    /// One, two and many places, now pictures two in a line and no longer rows: every one whole, from right under the two
    /// words on, side by side, none on another or off the screen.
    func testPlacesAsTiles() {
        for n in [1, 2, 8] {
            let app = open(n), wide = app.windows.firstMatch.frame.width
            app.buttons["Saved"].firstMatch.tap()
            let been = app.buttons["Been there"].firstMatch, tiles = app.buttons.matching(identifier: "place")
            XCTAssertTrue(been.waitForExistence(timeout: 10))
            for page in ["Saved", "Been there"] {
                if page == "Been there" { been.tap(); XCTAssertTrue(Trip.until(been, "isSelected == true", 2)) }
                XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 5), "\(page) with \(n) is empty"); shot("\(page) \(n)")
                let all = tiles.allElementsBoundByIndex.map { ($0.label, $0.frame) }
                XCTAssertGreaterThanOrEqual(all.count, min(n, 4), "\(page) with \(n)")
                XCTAssertLessThan(all[0].1.minY - been.frame.maxY, 60, "\(page) with \(n): the first place is far below the words")
                for (i, (name, f)) in all.enumerated() {
                    XCTAssertGreaterThanOrEqual(f.minX, 23, name); XCTAssertLessThanOrEqual(f.maxX, wide - 23, name)
                    XCTAssertEqual(f.width, (wide - 60) / 2, accuracy: 1, "\(name) is not half a line")
                    if i % 2 == 1 { XCTAssertEqual(f.minY, all[i - 1].1.minY, accuracy: 1, "\(name) does not stand beside the one before") }
                    for (other, g) in all[..<i] { XCTAssertFalse(f.insetBy(dx: 1, dy: 1).intersects(g), "\(name) lies on \(other)") }
                }
                // Every second place was visited twice.
                if page == "Been there", n > 1 { XCTAssertTrue(all.contains { $0.0.contains("2 visits") }, "nothing says how often") }
            }
        }
    }
}
