import StoreKitTest
import XCTest

/// The prices with the App Store's test products (CursiveTests/Cursive.storekit): waiting without "Loading" or a dash,
/// then three plans with every price, saving and day's share as the products say, at the normal and the largest text, with
/// nothing cut or covered; choosing a plan moves nothing and says what will be charged; and what comes after paying.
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
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '$' OR label CONTAINS '% off' OR label CONTAINS 'No price' OR label CONTAINS '—'")).firstMatch.exists)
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
        let said = ["Monthly. $9 a month. Renews automatically.",
                    "Yearly. $49 a year. Renews automatically. 14¢ a day.",
                    "Lifetime. $79 once. No renewals. 5¢ a day over five years." + (sale ? " 33 percent off: $119 from April 1." : "")]
        for (row, words) in zip(rows, said) { XCTAssertEqual(row.label, words) }
        XCTAssertTrue(rows[2].isSelected, "Lifetime is not chosen from the start"); XCTAssertEqual(main.label, "Get Cursive for life")
        if size == "normal" {
            // Choosing a plan moves nothing, and what will be charged stands by the button.
            let still = rows.map(\.frame) + [main.frame]
            for (i, action, charge) in [(0, "Get Cursive monthly", "$9 today, then every month until you cancel."), (1, "Get Cursive yearly", "$49 today, then every year until you cancel."),
                                        (2, "Get Cursive for life", "$79 today. No renewals.")] {
                rows[i].tap(); XCTAssertTrue(Trip.until(rows[i], "isSelected == true")); shot("pro chosen \(i)")
                XCTAssertEqual(rows.filter(\.isSelected).count, 1)
                XCTAssertEqual(main.label, action); XCTAssertTrue(app.staticTexts[charge].firstMatch.exists, "not said: \(charge)")
                XCTAssertEqual(rows.map(\.frame) + [main.frame], still, "choosing moved the page")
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
