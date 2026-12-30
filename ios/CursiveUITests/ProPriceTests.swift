import StoreKitTest
import XCTest

/// The prices with the App Store's test products (CursiveTests/Cursive.storekit): waiting without "Loading" or a dash,
/// then three plans with every price, saving and day's share as the products say, at the normal and the largest text, with
/// nothing cut or covered; choosing a plan moves nothing, and says what will be charged and whether it goes on; and what
/// comes after paying.
@MainActor final class ProPriceTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = true }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }

    /// The test App Store, with nothing bought.
    static func shop() throws -> SKTestSession {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "CursiveTests/Cursive.storekit")
        let session = try SKTestSession(contentsOf: file); session.resetToDefaultState(); session.clearTransactions(); session.disableDialogs = true
        return session
    }
    /// On a simulator's first launch the test App Store starts late: Try again must then get the prices.
    static func waitForPrices(_ app: XCUIApplication) {
        let priced = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'plan.' AND label CONTAINS '$'")).firstMatch, again = app.buttons["Try again"].firstMatch
        for _ in 0..<4 where !priced.waitForExistence(timeout: 15) { if again.exists { again.tap() } }
        XCTAssertTrue(priced.exists, "the prices did not arrive")
    }
    /// Lifetime's launch price ends on this day (Engine/Offer.swift).
    static var launch: Bool { Date.now < Calendar.current.date(from: DateComponents(year: 2027, month: 4, day: 1))! }
    /// The links under the button, as they stand from the left. Restore and Terms are never tapped in a test: one asks for the
    /// Apple Account, the other leaves the app.
    static func links(_ app: XCUIApplication) -> [XCUIElement] { ["seeDemo", "Restore", "Terms", "Privacy"].map { app.descendants(matching: .any)[$0].firstMatch } }
    /// Where it was and as large, to one point.
    private static func same(_ a: CGRect, _ b: CGRect) -> Bool { max(abs(a.minX - b.minX), abs(a.minY - b.minY), abs(a.maxX - b.maxX), abs(a.maxY - b.maxY)) <= 1 }

    /// The prices as someone sees them who has not paid, on our own places.
    private static let page = ["-doorless", "-noaccount", "-osmfixture", "-peaks", "-skyfixture", "good", "-screen", "pro", "-notpro"]

    func testNormal() throws { try check("normal", []) }
    func testLargest() throws { try check("largest", LargestTextTests.largest) }

    /// The App Store cannot be reached: the page is whole without a price, says so once, and the button tries again.
    func testNoPrices() async throws { try await noPrices("normal", []) }
    func testNoPricesLargest() async throws { try await noPrices("largest", LargestTextTests.largest) }
    private func noPrices(_ size: String, _ extra: [String]) async throws {
        let session = try Self.shop()
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .loadProducts)
        let app = Trip.open(Self.page + extra)
        XCTAssertTrue(app.buttons["Try again"].firstMatch.waitForExistence(timeout: 30), "no way to try again"); shot("pro \(size) failed")
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '$' OR label CONTAINS '% off' OR label CONTAINS 'percent off' OR label CONTAINS 'No price' OR label CONTAINS '—'")).firstMatch.exists)
        let why = app.staticTexts["storeProblem"].firstMatch
        for _ in 0..<8 where !why.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(why.isHittable, "nothing says why"); shot("pro \(size) failed end")
        try await session.setSimulatedError(nil, forAPI: .loadProducts)
    }

    /// Lifetime bought by someone who still subscribes: told plainly that the subscription goes on, with the way to stop it.
    func testLifetimeWhileSubscribed() async throws {
        let session = try Self.shop(); defer { session.clearTransactions() }
        try await session.buyProduct(identifier: "app.cursive.yearly", options: [])
        let app = XCUIApplication(); app.launchArguments = ["-doorless", "-noaccount", "-osmfixture", "-peaks", "-skyfixture", "good", "-tab", "You"]; app.launch()
        for name in ["Settings", "membershipRow", "changePlan"] { let b = app.buttons[name].firstMatch; XCTAssertTrue(b.waitForExistence(timeout: 20), "no \(name)"); b.tap() }
        Self.waitForPrices(app); shot("subscribed")
        XCTAssertFalse(app.buttons["Change to Yearly"].exists, "a plan already paid for is sold again")
        app.buttons["plan.lifetime"].firstMatch.tap(); app.buttons["Get Cursive for life"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Yours for good, but your subscription still renews. Cancel it to avoid another charge."].firstMatch.waitForExistence(timeout: 30), "nothing says that the subscription goes on")
        shot("lifetime while subscribed")
        XCTAssertTrue(app.buttons["cancelMembership"].firstMatch.exists, "no way to stop the subscription")
    }

    /// A membership that ran out while the app was away: its page says so as the app comes back, not at the next start.
    func testRunOutWhileAway() async throws {
        let session = try Self.shop(); defer { session.clearTransactions() }
        try await session.buyProduct(identifier: "app.cursive.yearly", options: [])
        let app = XCUIApplication(); app.launchArguments = ["-doorless", "-noaccount", "-osmfixture", "-peaks", "-skyfixture", "good", "-tab", "You"]; app.launch()
        for name in ["Settings", "membershipRow"] { let b = app.buttons[name].firstMatch; XCTAssertTrue(b.waitForExistence(timeout: 20), "no \(name)"); b.tap() }
        XCTAssertTrue(app.buttons["changePlan"].firstMatch.waitForExistence(timeout: 20), "not a member")
        XCUIDevice.shared.press(.home); XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10) || app.state == .runningBackgroundSuspended)
        try session.expireSubscription(productIdentifier: "app.cursive.yearly"); app.activate()
        XCTAssertTrue(app.buttons["See prices"].firstMatch.waitForExistence(timeout: 20), "the page still speaks of a membership that is over"); shot("run out")
    }

    private func check(_ size: String, _ args: [String]) throws {
        let session = try Self.shop(); defer { session.clearTransactions() }
        let app = XCUIApplication(); app.launchArguments = Self.page + ["-slowstore"] + args; app.launch()
        let location = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow While Using App"].firstMatch
        if location.waitForExistence(timeout: 3) { location.tap(); app.terminate(); app.launch() }
        XCTAssertTrue(app.staticTexts["prices"].firstMatch.waitForExistence(timeout: 30), "no prices")
        shot("pro \(size) waiting")
        let main = app.descendants(matching: .any)["actionMain"].firstMatch
        XCTAssertEqual(main.label, "Getting the prices")
        Self.waitForPrices(app); moment(0.5); shot("pro \(size) prices")
        let rows = ["monthly", "yearly", "lifetime"].map { app.buttons["plan.\($0)"].firstMatch }
        let sale = Self.launch
        let said = ["Monthly. $9.99 a month. Renews automatically.",
                    "Yearly. $49.99 a year. Renews automatically. 14¢ a day.",
                    "Lifetime. $80 once. No renewals. 5¢ a day over five years." + (sale ? " 33 percent off: $120 from April 1." : "")]
        for (row, words) in zip(rows, said) { XCTAssertEqual(row.label, words) }
        XCTAssertTrue(rows[2].isSelected, "Lifetime is not chosen from the start"); XCTAssertEqual(main.label, "Get Cursive for life")
        if size == "normal" {
            // Choosing a plan moves nothing: not the plans, not the button and not the links under it. What will be charged stands
            // by the button, and how to stop it only where something renews.
            let charges = ["$9.99 today, then every month until you cancel.", "$49.99 today, then every year until you cancel.", "$80 today. No renewals."]
            let stop = app.staticTexts["Cancel at least a day before it renews."].firstMatch, all = rows + [main] + Self.links(app), still = all.map(\.frame)
            XCTAssertFalse(stop.exists, "Lifetime is said to renew")
            for (i, action) in ["Get Cursive monthly", "Get Cursive yearly", "Get Cursive for life"].enumerated() {
                rows[i].tap(); XCTAssertTrue(Trip.until(rows[i], "isSelected == true"))
                moment(0.6); shot("pro chosen \(i)")   // the pressed one has sprung back
                XCTAssertEqual(rows.filter(\.isSelected).count, 1)
                XCTAssertEqual(main.label, action); XCTAssertEqual(charges.filter { app.staticTexts[$0].firstMatch.exists }, [charges[i]], "\(action): not what is charged")
                XCTAssertEqual(stop.exists, i < 2, "\(action): \(i < 2 ? "it does not say how to stop it" : "it is said to renew")")
                for (e, was) in zip(all, still) { let now = e.frame; XCTAssertTrue(Self.same(now, was), "\(action) moved '\(e.label)' from \(was) to \(now)") }
            }
        }
        // To the very end: nothing cut, covered or off the screen on the way.
        let scroll = app.scrollViews.firstMatch, last = app.buttons["Privacy"].firstMatch
        var problems: [String] = []
        for step in 0..<14 {
            let picture = XCUIScreen.main.screenshot()
            shot("pro \(size) \(step)"); problems += LargestTextTests.problems(app, picture, step: step)
            if last.isHittable, last.frame.maxY <= app.windows.firstMatch.frame.maxY { break }
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.7))
            start.press(forDuration: 0.01, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -300)), withVelocity: .fast, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(last.isHittable, "the last row cannot be reached")
        XCTAssertEqual(problems, [])
    }
}
