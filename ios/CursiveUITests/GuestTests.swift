import StoreKitTest
import XCTest

/// Whoever plans pays, and the friends they bring come free (docs/business-plan.md). Someone who has not paid opens a
/// friend’s invitation before any price, answers it, sees that plan and nothing else, and gets to the prices from there by
/// one quiet line. With the invented people of `-social` (no server) and the test App Store. They start as a new phone does,
/// so they reset the simulator's location permission and run only with TEST_RUNNER_PERMISSIONS=1. Pictures go to TEST_RUNNER_SHOTS.
@MainActor final class GuestTests: XCTestCase {
    private var shop: SKTestSession?
    private var asked: Bool { ProcessInfo.processInfo.environment["PERMISSIONS"] == "1" }
    override func setUpWithError() throws {
        try XCTSkipUnless(asked, "set TEST_RUNNER_PERMISSIONS=1")
        continueAfterFailure = false; shop = try ProPriceTests.shop()
    }
    override func tearDown() { if asked { shop?.clearTransactions(); FirstRunTests.allowLocation() } }

    private func shoot(_ name: String) {
        let shot = XCUIScreen.main.screenshot(), a = XCTAttachment(screenshot: shot); a.name = name; a.lifetime = .keepAlways; add(a)
        guard let folder = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? shot.pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
    }
    private func start(_ more: [String], new: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        if new { app.resetAuthorizationStatus(for: .location) } else { FirstRunTests.allowLocation() }
        app.launchArguments = ["-paywall", "-firstrun", "-firstrunreset", "-fresh", "-osmfixture", "-skyfixture", "good", "-social"] + more
        app.launch(); return app
    }
    private func free(_ app: XCUIApplication) -> XCUIElement { app.staticTexts["Plans you’re invited to are free."].firstMatch }
    private func code(_ app: XCUIApplication) -> XCUIElement { app.buttons["Enter invite code"].firstMatch }

    /// From the link in the message to the plan, with a new account and no payment.
    func testFromTheLinkToThePlan() {
        let app = start(["-signin"])
        XCTAssertTrue(app.buttons["Find my morning"].waitForExistence(timeout: 30)); XCTAssertTrue(Trip.until(code(app), "isHittable == true"), "no way in with a code"); shoot("guest-1-first")
        app.open(URL(string: "cursive://join/abcdefghijkm")!)
        XCTAssertTrue(app.staticTexts["Sign in to reply"].waitForExistence(timeout: 20), "the invitation did not open before the prices")
        XCTAssertTrue(app.staticTexts["This plan is free for you. The rest of Cursive is for paid members."].exists); shoot("guest-2-signin")
        let email = app.textFields["Email"]; email.tap(); email.typeText("sam@example.com"); app.buttons["Email me a code"].tap()
        let six = app.textFields["Code"]; XCTAssertTrue(six.waitForExistence(timeout: 10)); six.tap(); six.typeText("123456"); app.buttons["Continue"].firstMatch.tap()
        let name = app.textFields["Name"]; XCTAssertTrue(name.waitForExistence(timeout: 10)); name.tap(); name.typeText("Sam Ortiz"); app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["Maya invites you"].waitForExistence(timeout: 15), "no invitation after signing in")
        XCTAssertTrue(app.staticTexts["freeUntil"].exists, "how long it is free is not said")
        let yes = app.buttons["I’m in"].firstMatch; yes.tap(); XCTAssertTrue(Trip.until(yes, "isSelected == true"), "the answer is not kept"); shoot("guest-3-invited")
        app.buttons["Done"].firstMatch.tap()

        XCTAssertTrue(free(app).waitForExistence(timeout: 10), "a guest does not see their plans")
        XCTAssertFalse(app.descendants(matching: .any)["tabBar"].firstMatch.exists, "the rest of the app is open unpaid"); shoot("guest-4-plans")
        XCTAssertFalse(Trip.line(app, "East Peak").exists, "their own old plan is not one they were invited to")
        Trip.line(app, "Rodeo Beach").tap()
        XCTAssertTrue(app.buttons["Go"].firstMatch.waitForExistence(timeout: 10), "the plan did not open"); shoot("guest-5-plan")
        XCTAssertFalse(app.buttons["Invite friends"].exists, "a guest cannot ask others"); XCTAssertTrue(app.staticTexts["freeUntil"].exists)
        app.buttons["Back"].firstMatch.tap(); XCTAssertTrue(free(app).waitForExistence(timeout: 10))
    }

    /// The prices are one tap from a guest's plans, say that the invitation needs no payment, and lead back to them.
    func testThePricesAndBack() {
        let app = start(["-tripguest"], new: false), see = app.buttons["See membership prices"].firstMatch
        XCTAssertTrue(see.waitForExistence(timeout: 30), "no way to the prices"); XCTAssertGreaterThanOrEqual(see.frame.height, 44); see.tap()
        XCTAssertTrue(app.staticTexts["prices"].waitForExistence(timeout: 10)); ProPriceTests.waitForPrices(app); shoot("guest-6-prices")
        XCTAssertTrue(app.staticTexts["Your invitation works without paying."].exists, "a guest may think they have to pay")
        XCTAssertEqual(app.buttons["notNow"].firstMatch.label, "Back to Plans"); app.buttons["notNow"].firstMatch.tap()
        XCTAssertTrue(free(app).waitForExistence(timeout: 10)); XCTAssertTrue(Trip.until(see, "isHittable == true"))
    }

    /// On later starts a guest is on their plans at once. Paid for, the whole app opens on Home, with no place open: here
    /// location is known already, so nothing more is asked (the way in's own questions are `FirstRunTests/testAGuestPays`).
    func testAGuestPays() {
        let app = start(["-tripguest"], new: false)
        XCTAssertTrue(free(app).waitForExistence(timeout: 30), "a guest is asked to pay on the next start")
        XCTAssertFalse(app.descendants(matching: .any)["firstRun.promise"].exists)
        Self.pay(app)
        XCTAssertTrue(app.descendants(matching: .any)["tabBar"].firstMatch.waitForExistence(timeout: 20), "the app is not open for someone who has paid")
        XCTAssertTrue(app.buttons["Home"].firstMatch.isSelected, "it does not open on Home"); XCTAssertFalse(app.buttons["Plan it"].firstMatch.exists, "a place is open")
        XCTAssertFalse(free(app).exists); shoot("guest-7-paid")
    }
    /// From a guest's plans to a membership: Lifetime, which is chosen already.
    static func pay(_ app: XCUIApplication) {
        app.buttons["See membership prices"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["prices"].waitForExistence(timeout: 10)); ProPriceTests.waitForPrices(app)
        let main = app.buttons["Get Cursive for life"].firstMatch
        XCTAssertTrue(main.waitForExistence(timeout: 10), "Lifetime is not the one chosen")
        for _ in 0..<8 where !main.isHittable { app.swipeUp(velocity: .slow) }
        main.tap()
    }

    /// The last plan turned down: the way in is back.
    func testTurnedDown() {
        let app = start([])
        XCTAssertTrue(free(app).waitForExistence(timeout: 30))
        app.buttons["Can’t"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Find my morning"].waitForExistence(timeout: 10), "the way in did not come back")
        XCTAssertFalse(free(app).exists)
        // The code alone, for someone who installed the app from the message.
        XCTAssertTrue(Trip.until(code(app), "isHittable == true")); XCTAssertGreaterThanOrEqual(code(app).frame.height, 44); code(app).tap()
        XCTAssertTrue(app.textFields["Link or code"].waitForExistence(timeout: 10)); XCTAssertTrue(app.staticTexts["Join a plan for free"].exists); shoot("guest-8-code")
    }
}
