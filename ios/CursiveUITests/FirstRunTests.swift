import CoreLocation
import StoreKitTest
import XCTest

/// The way in (2026-12-29) on a fresh start: no question from iOS before "Use my location"; location allowed, refused, or
/// allowed but silent each go on to the prices as soon as it is known where they start. Those are the whole screen: nothing
/// of the app stands on it, and nothing leads round it, then or on any later start. Paid for, Home comes with no place open,
/// and neither the questions nor the prices come back. Whoever has already paid is on Home at once, and can skip the
/// questions. TEST_RUNNER_PERMISSIONS=1 runs them (the steps that need no answer from iOS are in
/// `FirstRunStepsTests`, always run); TEST_RUNNER_BIG=1 at the
/// largest text. Afterwards location is left undecided: `xcrun simctl privacy <id> grant location <bundle>` before tests
/// that expect it allowed. Pictures go to
/// TEST_RUNNER_SHOTS, else /tmp/fr. The silent case needs the simulator's location cleared first (`xcrun simctl location <id> clear`).
@MainActor final class FirstRunTests: XCTestCase {
    static let big = ProcessInfo.processInfo.environment["BIG"] == "1"
    static let fresh = ["-firstrun", "-firstrunreset", "-fresh", "-osmfixture", "-peaks", "-skyfixture", "good"]
        + (big ? LayoutTests.largest : [])
    let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    /// The test App Store, with nothing bought.
    private var shop: SKTestSession?

    /// They reset the simulator's location permission, so they run only when asked: TEST_RUNNER_PERMISSIONS=1.
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PERMISSIONS"] == "1", "set TEST_RUNNER_PERMISSIONS=1")
        continueAfterFailure = false
        shop = try ProPriceTests.shop()
    }

    /// Leaves the simulator as the other tests expect it: location allowed, the way in not finished, Skip's hold on
    /// location gone, nothing bought, and no question left over.
    override func tearDown() {
        guard ProcessInfo.processInfo.environment["PERMISSIONS"] == "1" else { return }
        shop?.clearTransactions()
        Self.allowLocation()
    }
    static func allowLocation() {
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        app.launchArguments = ["-firstrunreset", "-osmfixture"]
        app.launch()
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if ask.waitForExistence(timeout: 10) { ask.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allow While'")).firstMatch.tap() }
        app.terminate()
    }

    private func shoot(_ name: String) {
        let shot = XCUIScreen.main.screenshot(), a = XCTAttachment(screenshot: shot)
        a.name = name; a.lifetime = .keepAlways; add(a)
        let folder = ProcessInfo.processInfo.environment["SHOTS"] ?? "/tmp/fr"
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? shot.pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)/\(name)\(Self.big ? "-big" : "").png"))
    }

    private func start(_ args: [String] = FirstRunTests.fresh, reset: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        if reset { app.resetAuthorizationStatus(for: .location) }
        app.launchArguments = ["-noaccount"] + args
        app.launch()
        return app
    }

    private func any(_ id: String, _ app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    private func says(_ words: String, _ app: XCUIApplication) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch }

    /// Nothing from iOS on screen for a while.
    private func noQuestion(_ where_: String, for seconds: Double = 2) {
        XCTAssertFalse(system.alerts.firstMatch.waitForExistence(timeout: seconds), "iOS asked something on \(where_)")
    }

    private func answer(_ prefix: String) {
        let ask = system.alerts.firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 10), "iOS did not ask for location")
        ask.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch.tap()
    }

    /// The first three steps, with no question from iOS on any; returns when "Use my location" has been tapped.
    private func toLocation(_ app: XCUIApplication, _ name: String, paid: Bool = false) {
        toTown(app, name, paid: paid)
        noQuestion("the town step", for: 1)
        shoot("\(name)-3-town")
        app.buttons["Use my location"].tap()
    }

    /// What Cursive is for, with nothing promised for free, and what they would wake up for: two taps.
    private func toTown(_ app: XCUIApplication, _ name: String, paid: Bool = false) {
        XCTAssertTrue(any("firstRun.promise", app).waitForExistence(timeout: 20), "no first screen")
        noQuestion("the first screen")
        XCTAssertTrue(app.buttons["seeDemo"].firstMatch.exists, "no demo"); XCTAssertTrue(app.buttons["Enter invite code"].exists, "no way in for a guest")
        for word in ["free", "trial"] { XCTAssertFalse(says(word, app).exists, "the first screen says \(word)") }
        if paid { XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 10), "no way past the questions for someone who has paid") }
        else { XCTAssertFalse(app.buttons["Skip"].exists, "a way past the prices for someone who has not paid") }
        shoot("\(name)-1-promise")
        app.buttons["Find my morning"].tap()
        // XCTest sees the row and the button in it, both by this name; VoiceOver reads it once.
        let liked = app.buttons["A mountain view"].firstMatch
        XCTAssertTrue(liked.waitForExistence(timeout: 5))
        for other in ["Sunrise by the sea", "Surprise me"] { XCTAssertTrue(app.buttons[other].exists, "no \(other)") }
        moment(0.5); shoot("\(name)-2-taste")
        liked.tap()
        XCTAssertTrue(any("firstRun.town", app).waitForExistence(timeout: 5))
        moment(0.5)
    }

    /// It is known where they start, and that is all it takes: the prices, with no way round them.
    private func wall(_ app: XCUIApplication, _ name: String, started: Date, taps: Int) {
        XCTAssertTrue(app.staticTexts["prices"].firstMatch.waitForExistence(timeout: 30), "no prices")
        print("FIRSTRUN \(name): the prices after \(String(format: "%.1f", Date.now.timeIntervalSince(started))) s and \(taps) taps")
        ProPriceTests.waitForPrices(app); shoot("\(name)-4-prices")
        XCTAssertTrue(app.buttons["plan.lifetime"].firstMatch.isSelected, "Lifetime is not chosen from the start")
        for link in ["Enter invite code", "seeDemo", "Restore", "Terms", "Privacy"] { XCTAssertTrue(any(link, app).exists, "no \(link) at the foot of the prices") }
        alone(app); noQuestion("the prices", for: 1)
    }

    /// The whole way, with the test App Store: where they start, the prices, and once those are paid what can be connected,
    /// offered once. Then Home, with no place open on it, and neither the questions nor the prices come back.
    func testAllowedThenPaid() {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7749, longitude: -122.4194))
        let app = start(Self.fresh + ["-paywall", "-health", "notasked"]), started = Date.now
        toLocation(app, "allowed")
        answer("Allow While")
        wall(app, "allowed", started: started, taps: 3)
        XCTAssertTrue(app.staticTexts["$80 today. No renewals."].firstMatch.exists, "not said what Lifetime costs")
        let yearly = app.buttons["plan.yearly"].firstMatch, main = app.buttons["Get Cursive yearly"].firstMatch
        for _ in 0..<8 where !yearly.isHittable { app.swipeUp(velocity: .slow) }
        yearly.tap()
        XCTAssertTrue(main.waitForExistence(timeout: 5), "the button does not follow the plan")
        XCTAssertTrue(app.staticTexts["$49.99 today, then every year until you cancel."].firstMatch.exists, "not said what Yearly costs")
        for _ in 0..<8 where !main.isHittable { app.swipeUp(velocity: .slow) }
        main.tap()
        let connect = any("firstRun.connect", app)
        XCTAssertTrue(connect.waitForExistence(timeout: 20), "paid for, and nothing goes on"); shoot("allowed-5-connect")
        noQuestion("the step that connects", for: 1)
        connect.buttons["Continue"].firstMatch.tap()
        atHome(app); shoot("allowed-6-home")
        noQuestion("the app after paying", for: 1)
        app.terminate()
        let again = start(["-firstrun", "-paywall", "-fresh", "-osmfixture"], reset: false)
        XCTAssertTrue(any("tabBar", again).waitForExistence(timeout: 20), "the app does not open for someone who has paid")
        moment(3)   // the purchases are read again meanwhile
        for id in ["firstRun.promise", "prices"] { XCTAssertFalse(any(id, again).exists, "\(id) came back") }
    }

    /// The places near may take their time (-slowfeed holds them up for eight seconds): the prices do not wait for them.
    func testThePricesDoNotWait() {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7749, longitude: -122.4194))
        let app = start(Self.fresh + ["-paywall", "-slowfeed"])
        toLocation(app, "slow"); answer("Allow While")
        let answered = Date.now
        XCTAssertTrue(app.staticTexts["prices"].firstMatch.waitForExistence(timeout: 30), "no prices")
        XCTAssertLessThan(Date.now.timeIntervalSince(answered), 7.5, "the prices waited for the places near")
        moment(0.5); shoot("slow-4-prices"); alone(app)
    }

    /// Paid already, on a new phone, and every question answered: Home at once, with no price, nothing to connect and no
    /// place open, whether the places near have come or not.
    func testPaidAlready() {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7749, longitude: -122.4194))
        let app = start(Self.fresh + ["-paywall", "-pro", "-health", "notasked", "-slowfeed"])
        toLocation(app, "paid", paid: true); answer("Allow While")
        let answered = Date.now, bar = any("tabBar", app)
        while !bar.exists, Date.now.timeIntervalSince(answered) < 20 {
            for id in ["prices", "firstRun.connect"] { XCTAssertFalse(any(id, app).exists, "\(id) for someone who has paid already") }
        }
        XCTAssertLessThan(Date.now.timeIntervalSince(answered), 7.5, "Home waited for the places near")
        atHome(app); shoot("paid-4-home")
        noQuestion("Home", for: 1)
    }

    /// What is paid for, a tap from the first screen: the demo on the same mountain, then the first question.
    func testTheDemo() {
        let app = start(Self.fresh + ["-paywall"])
        XCTAssertTrue(app.buttons["seeDemo"].firstMatch.waitForExistence(timeout: 20), "no demo on the first screen"); shoot("demo-first-0")
        app.buttons["seeDemo"].firstMatch.tap()
        XCTAssertTrue(DemoUITests.words(app).waitForExistence(timeout: 10), "no demo"); shoot("demo-first-1")
        for _ in 0..<5 { DemoUITests.on(app); moment(0.4) }
        let on = app.descendants(matching: .any)["demo"].buttons["Find my morning"].firstMatch
        XCTAssertTrue(on.waitForExistence(timeout: 5), "no way on"); shoot("demo-first-2"); on.tap()
        XCTAssertTrue(app.buttons["A mountain view"].waitForExistence(timeout: 5), "it does not lead to the first question"); moment(0.5); shoot("demo-first-3")
        noQuestion("the demo", for: 1)
        XCTAssertFalse(any("tabBar", app).exists, "the app is open unpaid")
        // Closed, the first screen is as it was.
        app.buttons["Back"].firstMatch.tap(); app.buttons["seeDemo"].firstMatch.tap()
        XCTAssertTrue(DemoUITests.words(app).waitForExistence(timeout: 10)); app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Find my morning"].waitForExistence(timeout: 5)); XCTAssertTrue(any("firstRun.promise", app).exists)
    }

    /// From the prices the demo leads back to them, and to nothing else.
    func testTheDemoLeadsBackToThePrices() {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7749, longitude: -122.4194))
        let app = start(Self.fresh + ["-paywall"])
        toLocation(app, "demo-prices"); answer("Allow While")
        XCTAssertTrue(app.staticTexts["prices"].firstMatch.waitForExistence(timeout: 30), "no prices")
        let see = app.buttons["seeDemo"].firstMatch   // at the foot of the page
        for _ in 0..<8 where !see.isHittable { app.swipeUp(velocity: .slow) }
        see.tap()
        XCTAssertTrue(DemoUITests.words(app).waitForExistence(timeout: 10), "no demo"); shoot("demo-prices-5-demo")
        for _ in 0..<5 { DemoUITests.on(app); moment(0.4) }
        let on = app.descendants(matching: .any)["demo"].buttons["See prices"].firstMatch
        XCTAssertTrue(on.waitForExistence(timeout: 5), "no way back to the prices"); shoot("demo-prices-6-end")
        // Pressed where a finger would, as in `DemoUITests`.
        for _ in 0..<4 where !on.isHittable { app.swipeUp(velocity: .slow) }
        on.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(DemoUITests.words(app).waitForNonExistence(timeout: 5), "the demo is still there"); moment(); shoot("demo-prices-7-back")
        alone(app); noQuestion("the demo", for: 1)
    }

    /// Asked along by a friend on a new phone, and paying from there: the way in goes on with its questions, and
    /// the app is open.
    func testAGuestPays() {
        let app = start(Self.fresh + ["-paywall", "-social", "-tripguest"])
        XCTAssertTrue(app.staticTexts["Plans you\u{2019}re invited to are free."].firstMatch.waitForExistence(timeout: 30), "a guest is asked to pay")
        GuestTests.pay(app)
        XCTAssertTrue(any("firstRun.taste", app).waitForExistence(timeout: 20), "paid for, and nothing goes on")
        moment(0.5); shoot("guest-taste")
        app.buttons["Back"].firstMatch.tap(); XCTAssertTrue(app.buttons["Find my morning"].waitForExistence(timeout: 5))
        app.buttons["Skip"].firstMatch.tap()
        XCTAssertTrue(any("tabBar", app).waitForExistence(timeout: 20), "the app is not open for someone who has paid")
    }

    /// Not paid for: every later start is the prices at once, none of the first screens, and nothing leads round them.
    func testBackUnpaid() {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7749, longitude: -122.4194))
        // Location allowed and a feed kept, as after a first visit.
        let sky = ["-osmfixture", "-peaks", "-skyfixture", "good"], before = start(["-firstrunreset"] + sky)
        answer("Allow While")
        XCTAssertTrue(before.buttons["morning"].firstMatch.waitForExistence(timeout: 30), "nothing on Home"); XCTAssertTrue(before.staticTexts["Nearby"].firstMatch.waitForExistence(timeout: 10), "no places on Home"); before.terminate()
        for visit in 1...2 {
            let app = start(["-paywall"] + sky + (Self.big ? LayoutTests.largest : []), reset: false)
            XCTAssertTrue(app.staticTexts["prices"].firstMatch.waitForExistence(timeout: 20), "the prices did not come")
            for id in ["firstRun.promise", "firstRun.taste", "firstRun.town"] { XCTAssertFalse(any(id, app).exists, "the first screens again: \(id)") }
            ProPriceTests.waitForPrices(app); shoot("back-\(visit)-prices"); alone(app)
            // Left alone they stay.
            moment(3); alone(app)
            app.terminate()
        }
    }

    /// The same where nothing tells but that they saw the prices: the app was closed before a place near came, and iOS forgets
    /// a location that was allowed once.
    func testBackUnpaidWithNothingKept() {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7749, longitude: -122.4194))
        let app = start(Self.fresh + ["-paywall", "-slowfeed"]); toLocation(app, "once"); answer("Allow Once")
        XCTAssertTrue(app.staticTexts["prices"].firstMatch.waitForExistence(timeout: 30), "no prices"); app.terminate()
        let again = start(["-firstrun", "-paywall", "-fresh", "-slowfeed", "-osmfixture"])
        XCTAssertTrue(again.staticTexts["prices"].firstMatch.waitForExistence(timeout: 20), "the prices did not come"); shoot("once-again-prices")
        XCTAssertFalse(any("firstRun.promise", again).exists, "the first screens again"); alone(again)
    }

    func testRefused() {
        let app = start(), started = Date.now
        toLocation(app, "refused")
        answer("Don")
        typeTown(app, "refused")
        wall(app, "refused", started: started, taps: 4)
    }

    /// The town field, ready above the keyboard, with a line that says why.
    private func typeTown(_ app: XCUIApplication, _ name: String) {
        XCTAssertTrue(any("firstRun.line", app).waitForExistence(timeout: 10), "no word on why a town is asked for")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the town field is not ready")
        moment()   // the page scrolls the field above the keyboard
        let field = app.textFields["townField"].firstMatch
        XCTAssertLessThan(field.frame.maxY, app.keyboards.firstMatch.frame.minY, "the keyboard covers the town field")
        shoot("\(name)-3b-town-typing")
        // The names of towns are Apple's, so this one word needs a network.
        field.typeText("Oakland\n")
    }

    /// Allowed, but no new fix comes: the phone's last place known if it has one (the simulator keeps one), else
    /// the town field, ready. Either way the prices, never a wait without end.
    func testSilent() {
        let app = start(), started = Date.now
        toLocation(app, "silent")
        answer("Allow While")
        let line = any("firstRun.line", app), prices = app.staticTexts["prices"].firstMatch
        let deadline = Date.now + 20
        while !(line.exists && app.keyboards.firstMatch.exists), !prices.exists, Date.now < deadline { moment(0.2) }
        XCTAssertTrue(line.exists || prices.exists, "nothing 20 s after allowing")
        let asked = !prices.exists
        print("FIRSTRUN silent: \(asked ? "no place known, asked for a town" : "the last place known was used")")
        if asked { typeTown(app, "silent") }
        wall(app, "silent", started: started, taps: asked ? 4 : 3)
    }

    /// No places to be had (a build without Backend.xcconfig; offline takes the same path but is not run here): whoever has
    /// paid is on Home all the same, with one sentence and Try again. Skipped where the build has a backend.
    func testNoBackend() throws {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7749, longitude: -122.4194))
        let app = start(FirstRunTests.fresh.filter { $0 != "-osmfixture" } + ["-pro"])
        toLocation(app, "noplaces", paid: true)
        answer("Allow While")
        XCTAssertTrue(any("tabBar", app).waitForExistence(timeout: 20), "Home does not come without places")
        let line = any("morningsStopped", app), morning = app.buttons["morning"].firstMatch
        let deadline = Date.now + 30
        while !line.exists, !morning.exists, Date.now < deadline { moment(0.2) }
        if morning.exists { throw XCTSkip("this build has a backend: real places came") }
        XCTAssertTrue(line.exists, "no word when no places came")
        print("FIRSTRUN noplaces: \(line.label)")
        shoot("noplaces-4-home")
        app.buttons["Try again"].firstMatch.tap()
        XCTAssertTrue(line.waitForExistence(timeout: 30))
    }

    /// Paid already, on a new phone: past the way in at once, to a Home that knows no place yet.
    private func skipped(_ args: [String] = []) -> XCUIApplication {
        let app = start(Self.fresh + ["-pro"] + args)
        XCTAssertTrue(any("firstRun.promise", app).waitForExistence(timeout: 20)); app.buttons["Skip"].tap()
        XCTAssertTrue(app.staticTexts["Where are you?"].firstMatch.waitForExistence(timeout: 15), "Home does not ask where they are")
        return app
    }
    /// The two ways to give a place are whole targets clear of the bar.
    private func clear(_ app: XCUIApplication, _ names: String...) {
        let bar = any("tabBar", app).frame
        for name in names {
            let b = app.buttons[name].firstMatch
            XCTAssertTrue(b.waitForExistence(timeout: 10), "no \(name)"); XCTAssertGreaterThanOrEqual(b.frame.height, 44, name); XCTAssertLessThanOrEqual(b.frame.maxY, bar.minY, "\(name) sits under the bar")
        }
    }
    private func openTown(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["Choose a town"].firstMatch.tap()
        let field = app.textFields["townField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no field for a town"); XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the town field is not ready")
        return field
    }

    /// After Skip, Use my location asks iOS; refused, the way to Settings instead, and a town can be typed.
    func testWayBackRefused() {
        let app = skipped(); clear(app, "Use my location", "Choose a town")
        app.buttons["Use my location"].firstMatch.tap(); answer("Don")
        clear(app, "Turn on location", "Choose a town"); XCTAssertFalse(app.buttons["Use my location"].exists, "Use my location after iOS's answer")
        shoot("wayback-refused"); _ = openTown(app); shoot("wayback-refused-town")
    }

    /// A town with no connection: said so, and not that it was not found. Then Use my location, allowed: a morning.
    func testOfflineTown() {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7749, longitude: -122.4194))
        let app = skipped(["-offline"]); openTown(app).typeText("Oakland\n")
        XCTAssertTrue(says("no connection", app).waitForExistence(timeout: 10), "not said: no connection"); XCTAssertFalse(says("not found", app).exists); shoot("offline-town")
        app.swipeDown(velocity: .fast)
        let use = app.buttons["Use my location"].firstMatch
        XCTAssertTrue(Trip.until(use, "isHittable == true"), "the sheet does not close"); use.tap(); answer("Allow While")
        XCTAssertTrue(app.buttons["morning"].firstMatch.waitForExistence(timeout: 20), "no places after allowing"); XCTAssertFalse(app.staticTexts["Where are you?"].exists); shoot("offline-town-located")
    }

    /// The town typed is still there and can be tried again, as in the way in: nobody types it twice.
    func testOfflineTownIsKept() {
        let app = skipped(["-offline"]), field = openTown(app); field.typeText("Oakland\n")
        XCTAssertTrue(says("no connection", app).waitForExistence(timeout: 10), "not said: no connection")
        XCTAssertTrue((field.value as? String ?? "").contains("Oakland"), "the town typed is gone: \(field.value ?? "")"); XCTAssertTrue(app.buttons["Try again"].exists, "no Try again")
    }

    /// The same in the first run's town step.
    func testOfflineFirstRun() {
        let app = start(FirstRunTests.fresh + ["-offline"])
        toTown(app, "offline")
        let field = app.textFields["townField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5)); field.tap(); field.typeText("Oakland\n")
        let line = any("firstRun.line", app)
        XCTAssertTrue(line.waitForExistence(timeout: 10), "no word for the town")
        XCTAssertTrue(line.label.hasPrefix("There is no connection"), line.label)
        XCTAssertTrue((field.value as? String ?? "").contains("Oakland"), "the town typed is gone: \(field.value ?? "")")
        XCTAssertTrue(app.buttons["Try again"].exists, "no Try again")
        noQuestion("the town step offline", for: 1); shoot("offline-firstrun")
    }

    /// Skip at once, into the app with no question from iOS, and it never comes back.
    func testSkip() {
        let app = skipped(); noQuestion("Home after Skip", for: 5)
        clear(app, "Use my location", "Choose a town"); shoot("skip-home"); app.terminate()
        let again = start(["-firstrun", "-osmfixture", "-pro"], reset: false)
        XCTAssertTrue(any("tabBar", again).waitForExistence(timeout: 20)); XCTAssertFalse(any("firstRun.promise", again).exists, "the first run came back")
        noQuestion("the next start after Skip", for: 3)
    }
}

/// What the way in leaves behind, before it is paid for and after.
private extension XCTestCase {
    /// The prices are the whole screen: all three plans, nothing of the app, and no button that leads round them.
    @MainActor func alone(_ app: XCUIApplication) {
        XCTAssertEqual(app.staticTexts["prices"].firstMatch.label, "Join Cursive")
        for plan in ["monthly", "yearly", "lifetime"] { XCTAssertTrue(app.buttons["plan.\(plan)"].firstMatch.exists, "no \(plan)") }
        for id in ["tabBar", "startWorkout", "search", "morning", "nearby", "daylight", "Plan it"] { XCTAssertFalse(app.descendants(matching: .any)[id].firstMatch.exists, "\(id) is there unpaid") }
        for way in ["notNow", "Back", "Skip", "Close"] { XCTAssertFalse(app.buttons[way].firstMatch.exists, "\(way) leads round the prices") }
    }
    /// Home as it opens by itself: its best morning, and no place open on it.
    @MainActor func atHome(_ app: XCUIApplication) {
        XCTAssertTrue(app.descendants(matching: .any)["tabBar"].firstMatch.waitForExistence(timeout: 20), "the app is not open")
        XCTAssertTrue(app.buttons["Home"].firstMatch.isSelected, "it does not open on Home")
        XCTAssertTrue(app.buttons["morning"].firstMatch.waitForExistence(timeout: 30), "no morning on Home"); moment()
        for id in ["Plan it", "daylight", "skySwitch", "Back", "prices"] { XCTAssertFalse(app.descendants(matching: .any)[id].firstMatch.exists, "\(id) is there, and only Home should be") }
    }
}

/// The steps of the way in that need no answer from iOS, each opened by itself: nothing is cut or covered at the largest
/// text, the prices lead to Home once they are paid, the last one says how Apple Health and the watch stand, and the
/// language is chosen before everything else.
@MainActor final class FirstRunStepsTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func open(_ step: Int, _ args: [String] = []) -> XCUIApplication {
        Trip.open(["-noaccount", "-firstrunreset", "-fresh", "-osmfixture", "-peaks", "-skyfixture", "good", "-notpro", "-step", "\(step)"] + args)
    }
    private func any(_ id: String, _ app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    /// A name and its state are read as one.
    private func stands(_ name: String, _ state: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND label ENDSWITH %@", name, state)).firstMatch
    }

    func testPromiseLargest() { largest(0, "firstRun.promise") }
    func testTasteLargest() { largest(1, "firstRun.taste") }
    func testTownLargest() { largest(2, "firstRun.town") }
    func testConnectLargest() { largest(4, "firstRun.connect", ["-health", "notasked", "-watch", "missing"]) }
    private func largest(_ step: Int, _ id: String, _ args: [String] = []) {
        continueAfterFailure = true
        let app = open(step, args + LargestTextTests.largest)
        guard any(id, app).waitForExistence(timeout: 20) else { return XCTFail("no \(id)") }
        var problems: [String] = []
        for view in 0..<3 {
            moment(); picture("\(id) \(view)"); problems += LargestTextTests.problems(app, XCUIScreen.main.screenshot(), step: view)
            app.swipeUp(velocity: .slow)
        }
        XCTAssertEqual(Set(problems), [])
    }

    /// The prices as the way in has them, a page of their own with no way round. Paid for, and with nothing to connect, they
    /// lead straight to Home, with no place open on it.
    func testThePricesThenHome() throws {
        let shop = try ProPriceTests.shop(); defer { shop.clearTransactions() }
        // With these made-up mornings Home has one whatever iOS says of the phone's place.
        let app = open(3, ["-health", "connected", "-watch", "none", "-mornings", "near"])
        XCTAssertTrue(app.staticTexts["prices"].firstMatch.waitForExistence(timeout: 20), "no prices")
        ProPriceTests.waitForPrices(app); picture("prices"); alone(app)
        let main = app.buttons["Get Cursive for life"].firstMatch
        for _ in 0..<8 where !main.isHittable { app.swipeUp(velocity: .slow) }
        main.tap(); atHome(app); picture("home")
    }

    /// What is there to connect, each with its state, and one button that leads to iOS's own question and then into the app.
    func testConnect() {
        let app = open(4, ["-health", "notasked", "-watch", "missing"])
        XCTAssertTrue(stands("Apple Health", "Not connected", app).waitForExistence(timeout: 20), "Apple Health does not say how it stands")
        XCTAssertTrue(stands("Apple Watch", "Not installed", app).exists, "the watch does not say how it stands")
        XCTAssertEqual(app.buttons["plug"].firstMatch.label, "Install"); XCTAssertFalse(app.buttons["Not now"].exists, "a way round the question"); picture("connect")
        XCTAssertFalse(XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch.exists, "iOS asks before the tap")
        app.buttons["Continue"].firstMatch.tap(); XCTAssertTrue(any("tabBar", app).waitForExistence(timeout: 10), "Continue does not open the app")
    }
    /// Without a watch nobody is told about one, and once Health is connected there is only the way on.
    func testConnectedNoWatch() {
        let app = open(4, ["-health", "connected", "-watch", "none"])
        XCTAssertTrue(stands("Apple Health", "Connected", app).waitForExistence(timeout: 20)); XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Apple Watch'")).firstMatch.exists, "a watch nobody has")
        XCTAssertFalse(app.buttons["Not now"].exists); app.buttons["Open Cursive"].firstMatch.tap()
        XCTAssertTrue(any("tabBar", app).waitForExistence(timeout: 10), "it does not open the app")
    }

    /// The very first page turns into the language that is tapped, and goes on. It ends in English, which is kept.
    func testLanguage() {
        continueAfterFailure = true
        let app = Trip.open(["-noaccount", "-osmfixture", "-peaks", "-skyfixture", "good", "-pro", "-language"])
        guard any("language", app).waitForExistence(timeout: 20) else { return XCTFail("the language is not asked for") }
        choose("en", app); let title = app.staticTexts["Choose your language"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5)); picture("language")
        choose("de", app); XCTAssertTrue(title.waitForNonExistence(timeout: 5), "the page is still English"); XCTAssertFalse(app.buttons["Continue"].exists); picture("language German")
        choose("en", app); XCTAssertTrue(title.waitForExistence(timeout: 5), "it does not come back to English")
        app.buttons["Continue"].firstMatch.tap(); XCTAssertTrue(any("tabBar", app).waitForExistence(timeout: 10), "it does not go on")
    }
    private func choose(_ code: String, _ app: XCUIApplication) {
        let row = app.buttons["language.\(code)"].firstMatch
        for _ in 0..<4 where !row.isHittable { app.swipeUp(velocity: .slow) }
        for _ in 0..<8 where !row.isHittable { app.swipeDown(velocity: .slow) }
        row.tap()
    }
}
