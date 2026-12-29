import CoreLocation
import XCTest

/// The recording through the real screens: the clock, Back, and an app killed in the middle.
@MainActor final class OutingTests: XCTestCase {
    private func ticket() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-planfixture", "-notpro"]
        app.launch()
        OutingTests.open(app)
        return app
    }
    /// From the fixture's East Peak plan to its Start button. The simulator stands in San Francisco, 14 miles away.
    static func open(_ app: XCUIApplication, starts: Bool = true) {
        allowLocation(4)
        XCTAssertTrue(app.buttons["Plans"].firstMatch.waitForExistence(timeout: 60), "no Plans tab")
        app.buttons["Plans"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["East Peak"].firstMatch.waitForExistence(timeout: 10), "no plan")
        OutingTests.tap(app.staticTexts["East Peak"].firstMatch, in: app)
        XCTAssertTrue(app.buttons["Go"].firstMatch.waitForExistence(timeout: 10), "no ticket")
        app.buttons["Go"].firstMatch.tap()
        if starts { XCTAssertTrue(app.staticTexts["Start trip"].firstMatch.waitForExistence(timeout: 10), "no Start trip") }
    }
    /// Answers iOS's location question as a person would, if it is asked within so many seconds. Without this XCTest answers
    /// it by itself, and may refuse.
    static func allowLocation(_ wait: Double) {
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if ask.waitForExistence(timeout: wait), ask.buttons["Allow While Using App"].exists { ask.buttons["Allow While Using App"].tap() }
    }
    /// Taps a row of a page with the floating bar: scrolls it clear of the bar first, as a person would. `isHittable` says
    /// yes also under the bar.
    static func tap(_ row: XCUIElement, in app: XCUIApplication) {
        let bar = app.otherElements["tabBar"].firstMatch
        for _ in 0..<6 where bar.exists && row.frame.maxY > bar.frame.minY {
            app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.65)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.45)), withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTAssertFalse(bar.exists && row.frame.maxY > bar.frame.minY, "the row stays under the bar")
        row.tap()
    }
    /// Holds Start and answers the Health page if iOS shows it (once per install), as a person would.
    static func start(_ app: XCUIApplication, health: Bool = true) {
        app.staticTexts["Start trip"].firstMatch.press(forDuration: 1.2)
        allowLocation(1)
        let all = app.cells["UIA.Health.AuthSheet.AllCategoryButton"].firstMatch
        if all.waitForExistence(timeout: 5) {
            if health { all.tap() }
            // The buttons are below the list.
            func press(_ name: String) { for _ in 0..<4 where !(app.buttons[name].firstMatch.exists && app.buttons[name].firstMatch.isHittable) { app.swipeUp() }; app.buttons[name].firstMatch.tap() }
            if !health { press("Don’t Allow") } else {
                app.swipeUp()
                if app.buttons["Continue"].firstMatch.waitForExistence(timeout: 2) {
                    press("Continue")
                    let past = app.staticTexts["Past 30 Days and Future Data"].firstMatch
                    if past.waitForExistence(timeout: 5) { past.tap() }
                }
                press("Allow")
            }
        }
        XCTAssertTrue(app.buttons["finish"].firstMatch.waitForExistence(timeout: 20), "the recording did not start")
    }
    /// Holds Finish, as a person does.
    static func finish(_ app: XCUIApplication) { app.buttons["finish"].firstMatch.press(forDuration: 1.1) }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func elapsed(_ app: XCUIApplication) -> Int {
        let label = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Moving time'")).firstMatch.label
        let s = label.split(whereSeparator: { " ,".contains($0) }).last!.split(separator: ":").compactMap { Int($0) }
        return s.reduce(0) { $0 * 60 + $1 }
    }

    func testClockBackAndAKilledApp() {
        var app = ticket()
        sleep(12)   // reading the screen before starting
        OutingTests.start(app)
        XCTAssertLessThan(elapsed(app), 10, "the clock ran before Start")
        shot("recording")
        app.buttons["Back"].firstMatch.tap()
        let strip = app.buttons["recording"].firstMatch
        XCTAssertTrue(strip.waitForExistence(timeout: 10), "no way back to the recording")
        shot("after Back")
        XCTAssertTrue(app.buttons["Back"].firstMatch.isHittable, "the line covers the page's Back")
        sleep(2)
        strip.tap()
        XCTAssertTrue(app.buttons["finish"].firstMatch.waitForExistence(timeout: 10), "Back threw the recording away")
        XCTAssertGreaterThanOrEqual(elapsed(app), 4)
        app.terminate()   // as iOS or a crash would

        app = XCUIApplication(); app.launchArguments = ["-notpro"]; app.launch()
        let alert = app.alerts["Unfinished outing"].firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30), "the outing was lost")
        shot("offer")
        alert.buttons["Resume"].tap()
        XCTAssertTrue(app.buttons["finish"].firstMatch.waitForExistence(timeout: 10), "Resume did not open the recording")
        shot("resumed")
        OutingTests.finish(app)
        XCTAssertTrue(app.staticTexts["notReached"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Plans"].firstMatch.waitForExistence(timeout: 10))
        app.terminate(); app.launch()
        XCTAssertFalse(app.alerts["Unfinished outing"].waitForExistence(timeout: 5), "offered again after Finish")
    }

    /// One finger on the line looks back along it, one finger beside it turns the land. Drawn from a made-up recording.
    func testLookingBackAndTurning() {
        let app = XCUIApplication()
        app.launchArguments = ["-outing", "live", "-clock", "7:08"]
        app.launch()
        let land = app.descendants(matching: .any)["land"].firstMatch
        XCTAssertTrue(land.waitForExistence(timeout: 20))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Your route on the land'")).firstMatch.waitForExistence(timeout: 30), "no land")
        sleep(1)
        func at(_ x: Double, _ y: Double) -> XCUICoordinate { land.coordinate(withNormalizedOffset: .init(dx: x, dy: y)) }
        let before = XCUIScreen.main.screenshot().pngRepresentation
        at(0.2, 0.85).press(forDuration: 0.05, thenDragTo: at(0.5, 0.85))
        XCTAssertFalse(app.buttons["Back to live"].exists, "turning the land looked back")
        XCTAssertNotEqual(before, XCUIScreen.main.screenshot().pngRepresentation)
        shot("turned")
        at(0.5, 0.85).press(forDuration: 0.05, thenDragTo: at(0.2, 0.85))
        at(0.7, 0.565).press(forDuration: 0.05, thenDragTo: at(0.4, 0.62))
        XCTAssertTrue(app.buttons["Back to live"].waitForExistence(timeout: 3), "looking back did not start")
        XCTAssertTrue(app.staticTexts["At this point"].exists)
        let there = app.staticTexts["spot"].firstMatch.label
        XCTAssertTrue(there.contains(" ft high") && there.contains("/mi"), "height and pace at that place: \(there)")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Earlier · '")).firstMatch.exists, "no time")
        shot("looking back")
        app.buttons["Back to live"].tap()
        XCTAssertTrue(app.staticTexts["At this point"].waitForNonExistence(timeout: 3))
        app.buttons["Splits and details"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Hike details"].waitForExistence(timeout: 5))
        shot("details")
    }

    /// Hike, run or ride is chosen in one tap, kept for next time, leads the live page and stays with the outing.
    func testARun() {
        func at(_ north: Double) { XCUIDevice.shared.location = XCUILocation(location: CLLocation(
            coordinate: .init(latitude: 37.9235 + north / 111_195, longitude: -122.5965), altitude: 700, horizontalAccuracy: 5, verticalAccuracy: 5, timestamp: .now)) }
        at(-300)
        var app = ticket()
        app.buttons["Run"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Run"].firstMatch.isSelected)
        shot("start a run")
        OutingTests.start(app)
        let from = Date.now
        for k in 0..<40 { at(-300 + Double(k) * 3); Thread.sleep(until: from + Double(k + 1)) }
        let reading = app.staticTexts["reading"].firstMatch.label
        XCTAssertTrue(reading.contains("/mi now"), "a run leads with its pace, not: \(reading)")
        shot("running")
        // A tap is not a hold.
        app.buttons["finish"].firstMatch.tap()
        XCTAssertFalse(app.buttons["Done"].waitForExistence(timeout: 2), "one tap ended the outing")
        OutingTests.finish(app)
        XCTAssertTrue(app.buttons["Done"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["dayAndKind"].firstMatch.label.hasSuffix("Run"), "the outing forgot that it was a run")
        shot("finished run")
        // Done leads to the You tab with this outing on top; History under it keeps the bar.
        app.buttons["Done"].firstMatch.tap()
        let card = app.descendants(matching: .any)["weekCard"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), "no week card on the You tab"); sleep(3); shot("You")
        OutingTests.tap(card, in: app)
        XCTAssertTrue(app.staticTexts["History"].waitForExistence(timeout: 5)); sleep(2); shot("History under You")
        XCTAssertTrue(app.buttons["You"].firstMatch.isSelected)
        app.buttons["Plans"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["East Peak"].firstMatch.waitForExistence(timeout: 5), "the bar on History does not lead to Plans")
        XCTAssertFalse(app.staticTexts["History"].exists)
        app.terminate(); app = ticket()
        XCTAssertTrue(app.buttons["Run"].firstMatch.isSelected, "the last choice was not kept")
        app.buttons["Hike"].firstMatch.tap()
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7793, longitude: -122.4193))
    }

    /// A real walk through the whole app: the simulator is moved 400 m up to East Peak, a public summit.
    func testAWalkToThePlace() {
        func at(_ north: Double) { XCUIDevice.shared.location = XCUILocation(location: CLLocation(
            coordinate: .init(latitude: 37.9235 + north / 111_195, longitude: -122.5965), altitude: 700, horizontalAccuracy: 5, verticalAccuracy: 5, timestamp: .now)) }
        at(-400)
        let app = ticket()
        OutingTests.start(app)
        let from = Date.now
        for k in 0...50 { at(-400 + Double(k) * 8); Thread.sleep(until: from + Double(k + 1)) }
        shot("at the place")
        Thread.sleep(until: from + 65)
        OutingTests.finish(app)
        XCTAssertTrue(app.buttons["Collect your stamp"].firstMatch.waitForExistence(timeout: 10), "reached the place, and no stamp")
        sleep(2)
        shot("walked")
        let line = app.staticTexts["summary"].firstMatch.label
        XCTAssertTrue(["0.24 mi", "0.25 mi", "0.26 mi"].contains { line.hasPrefix($0) }, "400 m is 0.25 mi, not: \(line)")
        // Its stamp, all the way into the book on the You tab.
        app.buttons["Collect your stamp"].firstMatch.tap()
        let mark = app.buttons["postmark"].firstMatch
        XCTAssertTrue(mark.waitForExistence(timeout: 25), "no stamp was printed"); mark.press(forDuration: 1.2)
        app.buttons["Put it in my book"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Your book"].firstMatch.waitForExistence(timeout: 10), "the book did not open")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'stamp '")).firstMatch.waitForExistence(timeout: 5), "the stamp is not in the book")
        sleep(2); shot("in the book")
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Your book"].firstMatch.waitForExistence(timeout: 5), "Back from the book is not the You tab")
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7793, longitude: -122.4193))
    }

    private func fixture(_ name: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-outing", name, "-clock", "7:08"]
        app.launch()
        return app
    }

    /// The You card opens History; History opens an outing; its height line and its route show the same place; deleting it
    /// says what stays, and the list and the totals follow.
    func testHistory() {
        let app = fixture("you")
        let card = app.descendants(matching: .any)["weekCard"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        XCTAssertTrue(card.label.contains("this week"), card.label)
        sleep(4); shot("the You card")
        OutingTests.tap(card, in: app)
        XCTAssertTrue(app.staticTexts["History"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["been"].label, "You’ve been here 3 times")
        XCTAssertTrue(app.staticTexts["Fastest East Peak hike · 28:31"].waitForExistence(timeout: 10))
        app.buttons["Year"].tap()
        XCTAssertTrue(app.staticTexts["sums"].label.hasPrefix("4 outings"), app.staticTexts["sums"].label)
        sleep(2); shot("history")
        OutingTests.tap(app.buttons.matching(identifier: "outing").element(boundBy: 0), in: app)
        XCTAssertTrue(app.staticTexts["summary"].waitForExistence(timeout: 10))
        let line = app.descendants(matching: .any)["heightLine"].firstMatch, end = app.staticTexts["spot"].label
        line.coordinate(withNormalizedOffset: .init(dx: 0.9, dy: 0.5)).press(forDuration: 0.05, thenDragTo: line.coordinate(withNormalizedOffset: .init(dx: 0.45, dy: 0.5)))
        let there = app.staticTexts["spot"].label
        XCTAssertNotEqual(there, end)
        XCTAssertEqual(app.descendants(matching: .any)["land"].firstMatch.value as? String, there, "the land and the height line show two places")
        sleep(2); shot("an outing")
        for _ in 0..<5 where !app.buttons["Delete outing"].isHittable { app.staticTexts["summary"].swipeUp() }
        shot("its end")
        app.buttons["Delete outing"].tap()
        let alert = app.alerts["Delete this outing?"].firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5)); shot("delete")
        alert.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["been"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["sums"].label.hasPrefix("3 outings"), app.staticTexts["sums"].label)
    }

    /// Two visits on one route: the difference is of the one chosen, and its splits add up to its total.
    func testCompareAndSplits() {
        var app = fixture("history")
        OutingTests.tap(app.buttons["Compare"].firstMatch, in: app)
        XCTAssertTrue(app.staticTexts["comparing"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["comparing"].label, "3 hikes on the same 1.12 mi route")
        func visit(_ i: Int) -> XCUIElement { app.buttons.matching(identifier: "visit").element(boundBy: i) }
        XCTAssertTrue(visit(0).label.contains("Personal best"), visit(0).label)
        XCTAssertTrue(visit(1).isSelected); let first = app.staticTexts["versus"].label
        visit(2).tap()
        XCTAssertTrue(visit(2).isSelected); let second = app.staticTexts["versus"].label
        XCTAssertNotEqual(first, second)
        visit(0).tap()
        XCTAssertEqual(app.staticTexts["versus"].label, second, "the best keeps the visit it was set against")
        sleep(2); shot("compare")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Splits of'")).firstMatch.tap()
        let rows = app.buttons.matching(identifier: "split")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(rows.element(boundBy: 1).isSelected)
        let there = app.staticTexts["spot"].label
        rows.element(boundBy: 0).tap()
        XCTAssertTrue(rows.element(boundBy: 0).isSelected); XCTAssertNotEqual(app.staticTexts["spot"].label, there)
        sleep(1); shot("splits")
        // The end of the height line belongs to the last split.
        let line = app.descendants(matching: .any)["heightLine"].firstMatch
        line.coordinate(withNormalizedOffset: .init(dx: 0.3, dy: 0.5)).press(forDuration: 0.05, thenDragTo: line.coordinate(withNormalizedOffset: .init(dx: 0.98, dy: 0.5)))
        XCTAssertTrue(rows.element(boundBy: 1).isSelected)

        app = fixture("different")
        XCTAssertTrue(app.staticTexts["comparing"].waitForExistence(timeout: 20))
        for name in ["versus", "gain", "change"] { XCTAssertFalse(app.staticTexts[name].exists, "\(name) between different routes") }
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'slower' OR label CONTAINS 'best'")).firstMatch.exists)
        shot("different routes")
    }

    /// The share sheet opens with the route's file in it.
    func testShareRoute() {
        let app = fixture("finished")
        XCTAssertTrue(app.staticTexts["summary"].waitForExistence(timeout: 20))
        let share = app.buttons["Share route as GPX"].firstMatch
        for _ in 0..<6 where !share.isHittable { app.staticTexts["summary"].exists ? app.swipeUp(velocity: .slow) : () }
        share.tap()
        sleep(5); shot("share sheet")
        let save = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Save to Files'")).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 10)); save.tap()
        sleep(4); shot("save to files")
        let done = app.buttons["Save"].firstMatch
        if done.waitForExistence(timeout: 5) { done.tap(); sleep(2) }
        shot("saved")
    }

    /// The medal is struck, says what it is for, turns under a finger, and its picture leaves out both ends unless asked.
    func testMedal() {
        let app = fixture("finished"), open = app.buttons["Collect your medal"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 30)); sleep(1); shot("summary with its medal")
        OutingTests.tap(open, in: app)
        let medal = app.descendants(matching: .any)["medal"].firstMatch
        XCTAssertTrue(medal.waitForExistence(timeout: 10))
        XCTAssertTrue(medal.label.hasPrefix("Gold medal"), medal.label)
        // The words come when it has been struck.
        XCTAssertTrue(app.staticTexts["medalTitle"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.staticTexts["medalTitle"].label, "Your first hike")
        sleep(3); shot("struck")
        medal.swipeLeft(); sleep(3); shot("turned")
        app.buttons["Share medal"].tap()
        let ends = app.descendants(matching: .any)["ends"].firstMatch
        XCTAssertTrue(ends.waitForExistence(timeout: 10)); sleep(3); shot("share medal")
        XCTAssertTrue(app.buttons["Share picture"].isEnabled)
        app.buttons["Close"].tap(); app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["summary"].waitForExistence(timeout: 5))
    }

    func testFinishedLeadsToHistoryAndHome() {
        var app = fixture("finished")
        XCTAssertTrue(app.buttons["Collect your stamp"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Back"].exists, "Back after Finish reopens the recording")
        app.buttons["View history"].tap()
        XCTAssertTrue(app.staticTexts["History"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["been"].label, "You’ve been here once")
        app = fixture("nogps")
        XCTAssertTrue(app.staticTexts["noGPS"].waitForExistence(timeout: 20))
        for name in ["summary", "spot"] { XCTAssertFalse(app.staticTexts[name].exists, "\(name) without a track") }
        app = fixture("empty")
        XCTAssertTrue(app.staticTexts["Your first route"].waitForExistence(timeout: 20))
    }

    /// Photos are asked for only by the person's own tap, and a refusal is taken without another word. It changes the
    /// simulator's permission, so it runs only when asked: TEST_RUNNER_PERMISSIONS=1.
    func testPhotosAskedThenRefused() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PERMISSIONS"] == "1", "set TEST_RUNNER_PERMISSIONS=1")
        XCUIApplication().resetAuthorizationStatus(for: .photos)
        let app = fixture("finished"), ask = app.buttons["Show photos you took on this outing"]
        XCTAssertTrue(ask.waitForExistence(timeout: 20))
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertFalse(system.waitForExistence(timeout: 3), "asked before the tap")
        ask.tap()
        XCTAssertTrue(system.waitForExistence(timeout: 10)); shot("photos question")
        system.buttons.element(boundBy: system.buttons.count - 1).tap()
        XCTAssertTrue(ask.waitForNonExistence(timeout: 5), "still asking after a no")
        XCTAssertTrue(app.staticTexts["summary"].exists)
        shot("photos refused")
    }

    /// Refused location, then allowed in Settings: the screen says what is wrong, and Start comes back.
    /// It changes the simulator's permission, so it runs only when asked: TEST_RUNNER_PERMISSIONS=1.
    func testLocationRefusedThenAllowed() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PERMISSIONS"] == "1", "set TEST_RUNNER_PERMISSIONS=1")
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        app.launchArguments = ["-planfixture", "-notpro"]
        app.launch()
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 20)); ask.buttons.element(boundBy: ask.buttons.count - 1).tap()
        OutingTests.open(app, starts: false)
        XCTAssertTrue(app.staticTexts["locationProblem"].waitForExistence(timeout: 5), "nothing says that location is off")
        shot("refused")
        XCTAssertFalse(app.staticTexts["Start trip"].exists, "a Start that cannot start")
        XCTAssertEqual(app.buttons["actionMain"].firstMatch.label, "Open Settings"); XCTAssertTrue(app.buttons["actionMain"].firstMatch.isHittable)
        // By hand from the first page: in the simulator "Open Settings" does not land on Cursive's own page.
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch()
        for name in ["Privacy & Security", "Location Services", "Cursive", "While Using the App"] {
            let row = settings.staticTexts[name].firstMatch
            for _ in 0..<8 where !(row.exists && row.isHittable) { settings.swipeUp(); _ = row.waitForExistence(timeout: 1) }
            row.tap()
        }
        shot("settings")
        app.activate()
        XCTAssertTrue(app.staticTexts["Start trip"].firstMatch.waitForExistence(timeout: 10), "allowed, and Start did not come back")
        OutingTests.start(app)
        XCTAssertFalse(app.staticTexts["locationProblem"].exists)
        shot("allowed")
        OutingTests.finish(app)
    }
}
