import XCTest

/// Audit finding 32: the arrow beside typed words reported a 16 x 13 pt frame and a tap beside it missed. A wish is typed in
/// the search now, which has no arrow; the arrow is left where a friend is added by username. It is a 44 pt square, and a
/// tap 21 pt from its centre is taken.
@MainActor final class SendArrowTests: XCTestCase {
    func testArrowIsA44Target() {
        let app = Trip.open(Trip.places + ["-pro", "-social", "-tab", "You", "-screen", "friends"])
        let field = app.descendants(matching: .any)["field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 60), "no field on Friends")
        let send = app.buttons["send"].firstMatch; XCTAssertFalse(send.exists, "an arrow with nothing typed")
        field.tap(); XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "a tap on the field does not type")
        app.typeText("nobody")
        XCTAssertTrue(send.waitForExistence(timeout: 5), "no arrow")
        XCTAssertGreaterThanOrEqual(send.frame.width, 44); XCTAssertGreaterThanOrEqual(send.frame.height, 44)
        // 15 left and 15 up of the centre: 21 pt away, inside the 44 square. Taken, the keyboard goes; anywhere else on the
        // field it would stay.
        send.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: -15, dy: -15)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "a tap 21 pt from the arrow's centre was not taken")
    }
}

/// The rest of audit finding 32: "Map", "Filters", the rows of the filters and "Membership" are targets of 44 pt or more.
@MainActor final class SmallTargetTests: XCTestCase {
    private func check(_ e: XCUIElement, _ name: String) {
        XCTAssertTrue(e.waitForExistence(timeout: 60), "no \(name)")
        XCTAssertGreaterThanOrEqual(e.frame.width, 44, "\(name) is narrower than 44 pt")
        XCTAssertGreaterThanOrEqual(e.frame.height, 44, "\(name) is shorter than 44 pt")
    }
    private func shoot(_ name: String) -> XCUIScreenshot { let s = XCUIScreen.main.screenshot(), a = XCTAttachment(screenshot: s); a.name = name; a.lifetime = .keepAlways; add(a); return s }

    func testHomeTargets() {
        continueAfterFailure = false
        let app = Trip.open(Trip.places + ["-pro"])
        check(app.buttons["search"].firstMatch, "Search"); check(app.buttons["Map"].firstMatch, "Map")
        // "Filters", and "Filters 1" where a kind is off. It stands beside "Nearby", further down.
        let filters = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Filters'")).firstMatch, bar = app.otherElements["tabBar"].firstMatch
        check(filters, "Filters"); Trip.lift(filters, over: bar, in: app); filters.tap()
        // Each row is one element carrying the switch's value; no smaller system switch inside it.
        let rows = app.toggles
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5), "no rows in Filters")
        XCTAssertEqual(rows.count, 5, "Filters has five rows"); XCTAssertEqual(app.switches.count, 0, "a system switch reports its own small frame")
        for (i, r) in rows.allElementsBoundByIndex.enumerated() { check(r, "Filters row \(i + 1)") }
        let first = rows.firstMatch, words = first.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        // A test that broke off may have left it off.
        if first.value as? String == "0" { words.tap(); XCTAssertTrue(Trip.until(first, "value == '1'")) }
        words.tap(); XCTAssertTrue(Trip.until(first, "value == '0'"), "a tap on the row's words did not switch it")
        // The sheet is opaque paper: nothing of the page shows between a row's word and its switch (audit 29).
        let cg = shoot("Filters").image.cgImage!, k = CGFloat(cg.width) / app.windows.firstMatch.frame.width
        var px = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        for r in rows.allElementsBoundByIndex {
            ctx.draw(cg, in: CGRect(x: -r.frame.midX * k, y: r.frame.midY * k - CGFloat(cg.height), width: CGFloat(cg.width), height: CGFloat(cg.height)))
            XCTAssertGreaterThan(Int(px[0]), 251, "the page shows through"); XCTAssertGreaterThan(Int(px[2]), 246, "the page shows through")
        }
        // Closed with a kind off, Home says so.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        let one = app.buttons["Filters 1"].firstMatch
        XCTAssertTrue(one.waitForExistence(timeout: 5), "nothing on Home says a filter is on"); _ = shoot("Filters 1")
        // Put back, so Home is whole for the next test.
        XCTAssertTrue(Trip.until(one, "isHittable == true")); one.tap(); XCTAssertTrue(first.waitForExistence(timeout: 5)); words.tap()
        XCTAssertTrue(Trip.until(first, "value == '1'"), "a second tap did not switch it back")
    }

    func testMembershipRow() {
        let app = Trip.open(Trip.places + ["-notpro", "-tab", "You", "-screen", "settings"]), row = app.buttons["membershipRow"].firstMatch
        check(row, "Membership")
        for _ in 0..<6 where !row.isHittable { app.swipeUp() }
        row.tap()
        XCTAssertTrue(app.staticTexts["Membership"].firstMatch.waitForExistence(timeout: 5) && row.waitForNonExistence(timeout: 5), "it does not open")
    }
}
