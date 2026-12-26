import StoreKitTest
import XCTest

/// docs/brief-v1.md 5B on the simulator: the switch, iOS's question, a real message on the Lock Screen, and the plan it
/// opens in an app that is not running. Needs notifications not yet asked: uninstall the app before the run.
@MainActor final class SkyAlertUITests: XCTestCase {
    private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private let place = ["-open", "A peak above the clouds", "-osmfixture", "-peaks", "-skyfixture", "tomorrow", "-clock", "16:00", "-drive", "68", "-notpro", "-nowatched"]
    override func setUp() async throws { continueAfterFailure = false }

    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    /// Answers iOS's own questions; true when one about notifications was answered.
    @discardableResult private func answer(_ notifications: String, wait: Double = 5) -> Bool {
        let ask = home.alerts.containing(NSPredicate(format: "label CONTAINS 'Notifications'")).firstMatch
        guard ask.waitForExistence(timeout: wait) else { return false }
        shot("asked"); ask.buttons[notifications].firstMatch.tap(); return true
    }
    private func open(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["-doorless"] + args; app.launch()
        let location = home.buttons["Allow While Using App"].firstMatch
        if location.waitForExistence(timeout: 6) { location.tap() }
        return app
    }
    private func theSwitch(_ app: XCUIApplication) -> XCUIElement {
        let s = app.switches["skySwitch"].firstMatch
        // On a busy Mac a first start can take a minute, and iOS asks for the location only then.
        let location = home.buttons["Allow While Using App"].firstMatch, end = Date.now + 240
        while !s.waitForExistence(timeout: 5), Date.now < end { if location.exists { location.tap() } }
        XCTAssertTrue(s.exists, "no switch on the place page")
        let bar = app.otherElements["actionBar"].firstMatch.frame
        for _ in 0..<4 where s.frame.maxY > bar.minY - 40 { app.swipeUp(velocity: .slow); sleep(1) }
        return s
    }

    func testTheMessageComesAndOpensItsPlan() {
        let app = open(place + ["-screen", "place", "-alertsoon", "30"])
        let s = theSwitch(app)
        XCTAssertFalse(home.alerts.firstMatch.exists, "iOS asked before the tap")
        shot("switch off")
        XCTAssertEqual(s.value as? String, "0"); s.tap()
        XCTAssertTrue(home.alerts.firstMatch.waitForExistence(timeout: 30), "iOS did not ask"); shot("switch turning")
        answer("Allow"); shot("switch watching")
        sleep(3); shot("switch on")
        XCTAssertTrue(app.staticTexts["We’ll watch the forecast here. If it looks good, we’ll tell you at 7 PM the night before."].exists, "nothing says what happens next")
        XCTAssertEqual(theSwitch(app).value as? String, "1")
        app.terminate()
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
        let note = home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'East Peak, tomorrow'")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 90), "no message came")
        sleep(2); shot("lock screen as it came")
        // Woken, so the clock and the message's age are now's: at rest the always-on screen is drawn minutes ahead. iOS may
        // by then have folded the message into "1 Notification" at the foot.
        XCUIDevice.shared.press(.home); sleep(1)
        if !note.isHittable { home.staticTexts["1 Notification"].firstMatch.tap(); sleep(2) }
        shot("lock screen")
        let said = note.label; print("message: \(said)")
        XCTAssertFalse(said.contains(" ago"), "an old message: \(said)")
        XCTAssertTrue(said.contains("Fog below, clear above. Leave by "), said)
        XCTAssertEqual(app.state, .notRunning, "the app was still running")
        note.tap()
        let open = home.buttons["Open"].firstMatch; if open.waitForExistence(timeout: 2) { open.tap() }
        XCTAssertTrue(app.buttons["Invite friends"].firstMatch.waitForExistence(timeout: 60), "the tap did not open a plan")
        sleep(3); shot("plan")
        XCTAssertEqual(app.staticTexts["frostCaption"].firstMatch.label, "East Peak")
        // The ticket is for tomorrow, as the message says, and gives its times.
        let day = Date.now.addingTimeInterval(86_400).formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", day)).firstMatch.exists, "the ticket is not for \(day)")
        let words = said.replacingOccurrences(of: "\u{202F}", with: " ")
        for (before, line) in [("Leave by ", "Leave at "), ("tomorrow ", "Sunrise at ")] {
            let t = String(words.components(separatedBy: before)[1].prefix { $0 != "." && $0 != "," }).trimmingCharacters(in: .whitespaces)
            let shown = app.staticTexts.allElementsBoundByIndex.map { $0.label.replacingOccurrences(of: "\u{202F}", with: " ") }
            XCTAssertTrue(shown.contains { $0.contains(line + t) }, "'\(line)\(t)' is not on the ticket: \(shown)")
        }
        // The plan is kept, and closing it shows it on Plans.
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["countdown"].firstMatch.waitForExistence(timeout: 10), "the plan is not on Plans"); shot("plans")
    }

    /// Thursday's message opens the weekend: one good place is one pick, never the same place again, and a line says so.
    func testTheWeekend() throws {
        // A purchase left by another test would make this phone Pro.
        let shop = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "CursiveTests/Cursive.storekit")
        try SKTestSession(contentsOf: shop).clearTransactions()
        // Discover first, so its places are kept for the weekend: two of them stand high enough for the fog.
        let first = open(["-osmfixture"])
        XCTAssertTrue(first.staticTexts["East Peak"].firstMatch.waitForExistence(timeout: 60), "Discover has no places"); sleep(3); first.terminate()
        var args = place; args[args.firstIndex(of: "tomorrow")!] = "weekend"
        let app = open(args + ["-screen", "place", "-alertsoon", "15"])
        theSwitch(app).tap(); answer("Allow"); sleep(3)
        app.terminate()
        let note = home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'East Peak, Saturday'")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 60), "no weekend message"); print("message: \(note.label)"); shot("weekend message"); note.tap()
        XCTAssertTrue(app.staticTexts["This weekend"].firstMatch.waitForExistence(timeout: 60)); sleep(2); shot("weekend")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Fog below, clear above'")).count, 1, "one place more than once")
        XCTAssertTrue(app.staticTexts["One more this weekend"].exists, "the nearby pick is not offered")
        XCTAssertTrue(app.staticTexts["Your first pick is free. See the other one with Cursive Pro."].exists); XCTAssertTrue(app.buttons["See Pro options"].exists)
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'East Peak'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Invite friends"].firstMatch.waitForExistence(timeout: 20), "the pick has no plan")
    }

    /// The weekend page as Pro and as free sees it, with one to three places and a Friday before them, at the normal and
    /// the largest text: nothing cut or covered, the lines count right, and every pick opens its plan.
    func testTheWeekendPage() {
        continueAfterFailure = true
        for (name, args, lines) in [("three", ["-weekend", "3", "-pro"], []), ("friday", ["-weekend", "4", "-pro"], ["Mount Diablo"]),
                                    ("two", ["-weekend", "2", "-pro"], ["Just two this weekend", "Only East Peak and Muir Beach look good nearby. Check back Thursday for next weekend."]),
                                    ("free", ["-weekend", "3", "-notpro"], ["Two more this weekend", "Your first pick is free. See the other two with Cursive Pro."]),
                                    ("one", ["-weekend", "1", "-notpro"], ["Just one this weekend", "Only East Peak looks good nearby. Check back Thursday for next weekend."])] {
            for (size, extra) in [("normal", [String]()), ("largest", LargestTextTests.largest)] where size == "normal" || ["three", "free"].contains(name) {
                let app = open(["-osmfixture"] + args + extra)
                XCTAssertTrue(app.staticTexts["This weekend"].firstMatch.waitForExistence(timeout: 240), "no weekend page"); sleep(3)
                for l in lines { XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", l)).firstMatch.exists, "\(name): no '\(l)'") }
                let last = name == "three" || name == "friday" || name == "two" ? app.links.allElementsBoundByIndex.last! : name == "free" ? app.buttons["See Pro options"].firstMatch : app.staticTexts[lines[1]].firstMatch
                var problems: [String] = []
                for step in 0..<14 {
                    let picture = XCUIScreen.main.screenshot()
                    shot("weekend \(name) \(size) \(step)"); problems += LargestTextTests.problems(app, picture, step: step)
                    if last.exists, last.frame.maxY <= app.windows.firstMatch.frame.maxY - 24 { break }
                    let start = app.scrollViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.7))
                    start.press(forDuration: 0.01, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -300))); sleep(1)
                }
                XCTAssertEqual(problems, [], "\(name) \(size)")
                if name == "three", size == "normal" {
                    app.buttons.matching(NSPredicate(format: "label CONTAINS 'Muir Beach'")).firstMatch.tap()
                    XCTAssertTrue(app.buttons["Invite friends"].firstMatch.waitForExistence(timeout: 20), "the second pick has no plan")
                }
                app.terminate()
            }
        }
    }

    /// The place page with its switch at the normal and the largest text: nothing cut or covered, the last row clear of the bar.
    func testThePlacePage() {
        continueAfterFailure = true
        for (size, extra) in [("normal", [String]()), ("largest", LargestTextTests.largest)] {
            let app = open(place + ["-screen", "place"] + extra)
            XCTAssertTrue(app.switches["skySwitch"].firstMatch.waitForExistence(timeout: 240), "no switch")
            sleep(3)
            let scroll = app.scrollViews.firstMatch, last = app.staticTexts["© OpenStreetMap contributors"].firstMatch
            let bar = app.otherElements["actionBar"].firstMatch.frame.minY
            var problems: [String] = []
            for step in 0..<14 {
                let picture = XCUIScreen.main.screenshot()
                shot("place \(size) \(step)"); problems += LargestTextTests.problems(app, picture, step: step)
                if last.exists, last.frame.maxY <= bar - 24 { break }
                let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.7))
                start.press(forDuration: 0.01, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -300))); sleep(1)
            }
            XCTAssertEqual(problems, [], size)
            app.terminate()
        }
    }

    /// Free watches one place: the second one shows Pro, and its switch stays off.
    func testTheSecondPlaceShowsPro() {
        let app = open(place + ["-screen", "results"])
        let rows = app.buttons.matching(identifier: "resultRow")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 180)); sleep(2)
        rows.element(boundBy: 0).tap(); theSwitch(app).tap(); answer("Allow"); sleep(1)
        XCTAssertEqual(theSwitch(app).value as? String, "1")
        // The switch is above the drive.
        XCTAssertLessThan(theSwitch(app).frame.minY, app.staticTexts.matching(NSPredicate(format: "label CONTAINS ' away'")).firstMatch.frame.minY)
        app.buttons["Back"].firstMatch.tap(); sleep(1)
        rows.element(boundBy: 1).tap(); theSwitch(app).tap()
        XCTAssertTrue(app.staticTexts["Cursive Pro"].firstMatch.waitForExistence(timeout: 10), "the second place did not show Pro")
        shot("second place"); app.buttons["Close"].firstMatch.tap(); sleep(1)
        XCTAssertEqual(theSwitch(app).value as? String, "0")
    }

    /// Saved has the same switch for each place: free turns one on, the second shows Pro. At the normal and the largest text.
    func testSaved() {
        continueAfterFailure = true
        for (size, extra) in [("normal", [String]()), ("largest", LargestTextTests.largest)] {
            let app = open(["-places", "2", "-notpro", "-nowatched", "-skyfixture", "tomorrow"] + extra)
            app.buttons["You"].firstMatch.tap()
            // At the largest text the row starts behind the floating bar.
            let saved = app.buttons["Saved"].firstMatch, bar = app.buttons["Plans"].firstMatch
            for _ in 0..<5 where saved.frame.maxY > bar.frame.minY - 16 { app.swipeUp(velocity: .slow); sleep(1) }
            saved.tap()
            let all = app.switches.matching(identifier: "skySwitch")
            XCTAssertTrue(all.firstMatch.waitForExistence(timeout: 10), "no switch on Saved"); sleep(1); shot("saved \(size) top")
            for _ in 0..<8 where !(all.element(boundBy: 1).exists && all.element(boundBy: 1).isHittable) { app.swipeUp(velocity: .slow); sleep(1) }
            XCTAssertEqual(all.count, 2)
            all.element(boundBy: 0).tap(); answer("Allow"); sleep(1)
            XCTAssertEqual(all.element(boundBy: 0).value as? String, "1"); shot("saved \(size)")
            all.element(boundBy: 1).tap()
            XCTAssertTrue(app.staticTexts["Cursive Pro"].firstMatch.waitForExistence(timeout: 10), "the second place did not show Pro")
            app.buttons["Close"].firstMatch.tap(); sleep(1)
            XCTAssertEqual(all.element(boundBy: 1).value as? String, "0")
            app.terminate()
        }
    }

    /// Starting a trial says why, then iOS asks. Set TEST_RUNNER_TRIAL=1 and uninstall the app first: iOS asks only once.
    func testTheTrialAsksToRemind() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TRIAL"] == "1", "set TEST_RUNNER_TRIAL=1")
        let shop = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "CursiveTests/Cursive.storekit")
        let session = try SKTestSession(contentsOf: shop); session.resetToDefaultState(); session.clearTransactions(); session.disableDialogs = true
        defer { session.clearTransactions() }
        let app = open(["-screen", "pro"])
        let start = app.buttons["Start 7 days free"].firstMatch, again = app.buttons["Try again"].firstMatch
        // On a new install the test App Store answers only a later launch, as in ProPriceTests.
        for _ in 0..<3 where !start.waitForExistence(timeout: 20) { if again.exists { again.tap() }; if start.waitForExistence(timeout: 10) { break }; app.terminate(); app.launch() }
        XCTAssertTrue(start.waitForExistence(timeout: 40), "no trial offered")
        XCTAssertFalse(home.alerts.firstMatch.exists, "iOS asked before the trial"); start.tap()
        let why = app.alerts["Allow notifications next, so we can remind you 2 days before you are charged."].firstMatch
        XCTAssertTrue(why.waitForExistence(timeout: 20), "nothing says why"); shot("trial why"); why.buttons["Continue"].firstMatch.tap()
        XCTAssertTrue(answer("Allow", wait: 10), "iOS did not ask"); sleep(2); shot("trial started")
        app.terminate(); app.launch(); sleep(5)
        XCTAssertFalse(home.alerts.firstMatch.exists, "asked again at the next launch")
    }

    /// Set TEST_RUNNER_REFUSE=1 and uninstall the app first: iOS asks only once.
    func testRefused() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["REFUSE"] == "1", "set TEST_RUNNER_REFUSE=1")
        let app = open(place + ["-screen", "place"])
        theSwitch(app).tap()
        XCTAssertTrue(answer("Don’t Allow", wait: 30), "iOS did not ask")
        XCTAssertTrue(app.staticTexts["skyRefused"].waitForExistence(timeout: 5), "nothing says notifications are off")
        app.swipeUp(velocity: .slow); sleep(1); shot("refused")
        XCTAssertEqual(app.switches["skySwitch"].firstMatch.value as? String, "0")
        XCTAssertTrue(app.buttons["Open Settings"].exists)
    }
}
