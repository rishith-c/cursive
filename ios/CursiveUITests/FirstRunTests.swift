import CoreLocation
import StoreKitTest
import XCTest

/// The way in (2026-12-28) on a fresh start: no question from iOS before "Use my location"; location allowed, refused, or
/// allowed but silent each end on a real place near (fixture places, made-up sky) with its next sunrise, then the prices.
/// "Not now" goes back to that morning and opens nothing; paying opens the app there, and the way in never comes back.
/// Whoever has already paid can skip it. TEST_RUNNER_PERMISSIONS=1 runs them (the steps that need no answer from iOS are in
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
    private func toLocation(_ app: XCUIApplication, _ name: String) {
        toTown(app, name)
        noQuestion("the town step", for: 1)
        shoot("\(name)-3-town")
        app.buttons["Use my location"].tap()
    }

    /// What Cursive is for, with nothing promised for free, and what they would wake up for: two taps.
    private func toTown(_ app: XCUIApplication, _ name: String) {
        XCTAssertTrue(any("firstRun.promise", app).waitForExistence(timeout: 20), "no first screen")
        noQuestion("the first screen")
        XCTAssertTrue(app.buttons["seeDemo"].firstMatch.exists, "no demo"); XCTAssertTrue(app.buttons["Enter invite code"].exists, "no way in for a guest")
        for word in ["free", "trial"] { XCTAssertFalse(says(word, app).exists, "the first screen says \(word)") }
        XCTAssertFalse(app.buttons["Skip"].exists, "a way past the prices for someone who has not paid")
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

    /// Their place and its morning, the prices under it, and back: nothing else opens unpaid.
    private func place(_ app: XCUIApplication, _ name: String, started: Date, taps: Int) {
        XCTAssertTrue(any("firstRun.placeName", app).waitForExistence(timeout: 30), "no place")
        let took = Date.now.timeIntervalSince(started)
        print("FIRSTRUN \(name): first place after \(String(format: "%.1f", took)) s and \(taps) taps: \(any("firstRun.placeName", app).label)")
        let hour = any("firstRun.hour", app)
        XCTAssertTrue(hour.waitForExistence(timeout: 15), "no sunrise")
        XCTAssertTrue(hour.label.hasPrefix("Sunrise ") || hour.label == "No clear sunrise in this forecast.", hour.label)
        // Why that morning, or what happens when there is none, stands right under the hour.
        let why = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'fog below' OR label CONTAINS 'at sunrise' OR label CONTAINS 'Cursive tells you'")).firstMatch
        XCTAssertTrue(why.waitForExistence(timeout: 5), "no reason for the morning"); XCTAssertGreaterThanOrEqual(why.frame.minY, hour.frame.maxY - 1)
        moment(2); shoot("\(name)-4-place")   // the cloud opens
        noQuestion("the place", for: 1)
        prices(app, name)
        app.buttons["notNow"].tap()
        XCTAssertTrue(app.buttons["See prices"].waitForExistence(timeout: 5), "Not now does not lead back to the place")
        moment(0.5); shoot("\(name)-6-not-now")
        XCTAssertFalse(any("tabBar", app).exists, "the app is open unpaid")
        XCTAssertFalse(app.buttons["Back"].exists); XCTAssertFalse(app.buttons["Skip"].exists)
        noQuestion("the place after Not now", for: 1)
    }
    private func prices(_ app: XCUIApplication, _ name: String) {
        if app.buttons["See prices"].firstMatch.exists { app.buttons["See prices"].firstMatch.tap() }
        XCTAssertTrue(app.staticTexts["prices"].waitForExistence(timeout: 10), "no prices")
        XCTAssertTrue(app.buttons["notNow"].exists, "no way out of the prices")
        ProPriceTests.waitForPrices(app); shoot("\(name)-5-prices")
        for plan in ["lifetime", "yearly", "monthly"] { XCTAssertTrue(app.buttons["plan.\(plan)"].exists, "no \(plan)") }
    }

    /// The whole way, with the test App Store: paid for, what can be connected is offered once, then the app opens on the
    /// morning they saw, and never asks again.
    func testAllowedThenPaid() {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7749, longitude: -122.4194))
        let app = start(Self.fresh + ["-paywall", "-health", "notasked"]), started = Date.now
        toLocation(app, "allowed")
        answer("Allow While")
        place(app, "allowed", started: started, taps: 3)
        let there = any("firstRun.placeName", app).label, morning = any("firstRun.hour", app).label
        prices(app, "again")
        app.buttons["plan.yearly"].firstMatch.tap()
        let main = app.buttons["Get Cursive yearly"].firstMatch
        XCTAssertTrue(main.waitForExistence(timeout: 5), "the button does not follow the plan")
        for _ in 0..<8 where !main.isHittable { app.swipeUp(velocity: .slow) }
        main.tap()
        let connect = any("firstRun.connect", app)
        XCTAssertTrue(connect.waitForExistence(timeout: 20), "paid for, and nothing goes on"); shoot("allowed-7-connect")
        noQuestion("the step that connects", for: 1)
        connect.buttons["Continue"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 20), "the app did not open on their place")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", there)).firstMatch.exists, "not on \(there)")
        // The same day and hour as they saw, and the alerts right under it.
        let when = app.buttons["daylight"].firstMatch
        XCTAssertTrue(when.waitForExistence(timeout: 10), "no morning on the place"); shoot("allowed-8-paid")
        XCTAssertNotNil(Trip.minutes(morning), "no hour to compare: \(morning)"); XCTAssertEqual(Trip.minutes(when.label), Trip.minutes(morning), "not the morning they saw: \(when.label), \(morning)")
        let day = morning.replacing("Sunrise ", with: "").components(separatedBy: " at ")[0]
        XCTAssertTrue(when.label.localizedCaseInsensitiveContains(day), "another day: \(when.label), \(morning)")
        let alerts = app.switches["skySwitch"].firstMatch
        XCTAssertTrue(alerts.exists, "no alerts"); XCTAssertLessThan(alerts.frame.minY - when.frame.maxY, 100, "the alerts are not right under the morning")
        noQuestion("the app after paying", for: 1)
        app.terminate()
        let again = start(["-firstrun", "-paywall", "-fresh", "-osmfixture"], reset: false)
        XCTAssertTrue(any("tabBar", again).waitForExistence(timeout: 20), "the app does not open for someone who has paid")
        XCTAssertFalse(any("firstRun.promise", again).exists, "the way in came back")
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

    /// From the prices the demo ends on their own morning, and that leads back to the prices.
    func testTheDemoEndsOnTheirMorning() {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7749, longitude: -122.4194))
        let app = start(Self.fresh + ["-paywall"])
        toLocation(app, "demo-own"); answer("Allow While")
        XCTAssertTrue(any("firstRun.placeName", app).waitForExistence(timeout: 30), "no place")
        let there = any("firstRun.placeName", app).label
        XCTAssertTrue(app.buttons["See prices"].waitForExistence(timeout: 10)); app.buttons["See prices"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["prices"].waitForExistence(timeout: 10)); app.buttons["seeDemo"].firstMatch.tap()
        XCTAssertTrue(DemoUITests.words(app).waitForExistence(timeout: 10), "no demo"); shoot("demo-own-6-demo")
        for _ in 0..<4 { DemoUITests.on(app); moment(0.4) }
        // Nobody taps any more: the cloud closes, and opens on their own place.
        let name = any("firstRun.placeName", app)
        XCTAssertTrue(name.waitForExistence(timeout: 12), "it does not end on their own morning"); moment(); shoot("demo-own-7-morning")
        XCTAssertEqual(name.label, there); XCTAssertFalse(DemoUITests.words(app).exists)
        app.buttons["See prices"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["prices"].waitForExistence(timeout: 5))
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

    /// Not paid for: the next start is their own place, then the prices by themselves; "Not now" opens nothing.
    func testBackUnpaid() {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7749, longitude: -122.4194))
        // Location allowed and a feed kept, as after a first visit.
        let sky = ["-osmfixture", "-peaks", "-skyfixture", "good"], before = start(["-firstrunreset"] + sky)
        answer("Allow While")
        XCTAssertTrue(before.buttons["morning"].firstMatch.waitForExistence(timeout: 30), "nothing on Home"); XCTAssertTrue(before.staticTexts["Nearby"].firstMatch.waitForExistence(timeout: 10), "no places on Home"); before.terminate()
        for visit in 1...2 {
            let app = start(["-paywall"] + sky + (Self.big ? LayoutTests.largest : []), reset: false)
            XCTAssertTrue(any("firstRun.placeName", app).waitForExistence(timeout: 30), "not their own place")
            XCTAssertFalse(any("firstRun.promise", app).exists, "the first screens again")
            XCTAssertTrue(app.staticTexts["prices"].waitForExistence(timeout: 20), "the prices did not come")
            shoot("back-\(visit)-prices")
            app.buttons["notNow"].tap()
            XCTAssertTrue(app.buttons["See prices"].waitForExistence(timeout: 5)); moment(3); shoot("back-\(visit)-place")
            XCTAssertFalse(app.staticTexts["prices"].exists, "the prices came back by themselves after Not now")
            XCTAssertFalse(any("tabBar", app).exists, "the app is open unpaid")
            app.terminate()
        }
    }

    func testRefused() {
        let app = start(), started = Date.now
        toLocation(app, "refused")
        answer("Don")
        typeTown(app, "refused")
        place(app, "refused", started: started, taps: 4)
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
    /// the town field, ready. Either way a place, never a wait without end.
    func testSilent() {
        let app = start(), started = Date.now
        toLocation(app, "silent")
        answer("Allow While")
        let line = any("firstRun.line", app), name = any("firstRun.placeName", app)
        let deadline = Date.now + 20
        while !(line.exists && app.keyboards.firstMatch.exists), !name.exists, Date.now < deadline { moment(0.2) }
        XCTAssertTrue(line.exists || name.exists, "nothing 20 s after allowing")
        print("FIRSTRUN silent: \(name.exists ? "the last place known was used" : "no place known, asked for a town")")
        if !name.exists { typeTown(app, "silent") }
        place(app, "silent", started: started, taps: name.exists ? 3 : 4)
    }

    /// No places to be had (a build without Backend.xcconfig; offline takes the same path but is not run here): one
    /// sentence and Try again, and the prices can be seen all the same. Skipped where the build has a backend.
    func testNoBackend() throws {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7749, longitude: -122.4194))
        let app = start(FirstRunTests.fresh.filter { $0 != "-osmfixture" })
        toLocation(app, "noplaces")
        answer("Allow While")
        let line = any("firstRun.line", app), name = any("firstRun.placeName", app)
        let deadline = Date.now + 30
        while !(line.exists && app.buttons["Try again"].exists), !name.exists, Date.now < deadline { moment(0.2) }
        if name.exists { throw XCTSkip("this build has a backend: real places came") }
        XCTAssertTrue(line.exists, "no word when no places came")
        print("FIRSTRUN noplaces: \(line.label)")
        shoot("noplaces-4-place")
        app.buttons["Try again"].tap()
        XCTAssertTrue(line.waitForExistence(timeout: 30))
        app.buttons["See prices"].tap()
        XCTAssertTrue(app.staticTexts["prices"].waitForExistence(timeout: 5))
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

/// The steps of the way in that need no answer from iOS, each opened by itself: nothing is cut or covered at the largest
/// text, the last one says how Apple Health and the watch stand, and the language is chosen before everything else.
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
    func testConnectLargest() { largest(5, "firstRun.connect", ["-health", "notasked", "-watch", "missing"]) }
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

    /// What is there to connect, each with its state, and one button that leads to iOS's own question and then into the app.
    func testConnect() {
        let app = open(5, ["-health", "notasked", "-watch", "missing"])
        XCTAssertTrue(stands("Apple Health", "Not connected", app).waitForExistence(timeout: 20), "Apple Health does not say how it stands")
        XCTAssertTrue(stands("Apple Watch", "Not installed", app).exists, "the watch does not say how it stands")
        XCTAssertEqual(app.buttons["plug"].firstMatch.label, "Install on your watch"); XCTAssertFalse(app.buttons["Not now"].exists, "a way round the question"); picture("connect")
        XCTAssertFalse(XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch.exists, "iOS asks before the tap")
        app.buttons["Continue"].firstMatch.tap(); XCTAssertTrue(any("tabBar", app).waitForExistence(timeout: 10), "Continue does not open the app")
    }
    /// Without a watch nobody is told about one, and once Health is connected there is only the way on.
    func testConnectedNoWatch() {
        let app = open(5, ["-health", "connected", "-watch", "none"])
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
