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
    static func open(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["Plans"].firstMatch.waitForExistence(timeout: 60), "no Plans tab")
        app.buttons["Plans"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["East Peak"].firstMatch.waitForExistence(timeout: 10), "no plan")
        app.staticTexts["East Peak"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Go"].firstMatch.waitForExistence(timeout: 10), "no ticket")
        app.buttons["Go"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Start trip"].firstMatch.waitForExistence(timeout: 10), "no Start trip")
    }
    /// Holds Start and answers the Health page if iOS shows it (once per install), as a person would.
    static func start(_ app: XCUIApplication, health: Bool = true) {
        app.staticTexts["Start trip"].firstMatch.press(forDuration: 1.2)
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
        // Where the made-up walk ends, so the phone's own position does not pull the line away.
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.92249, longitude: -122.59802))
        defer { XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7793, longitude: -122.4193)) }
        let app = XCUIApplication()
        app.launchArguments = ["-outing", "live"]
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
        at(0.7, 0.53).press(forDuration: 0.05, thenDragTo: at(0.45, 0.58))
        XCTAssertTrue(app.buttons["Back to live"].waitForExistence(timeout: 3), "looking back did not start")
        XCTAssertTrue(app.staticTexts["At this point"].exists)
        let there = app.staticTexts["spot"].firstMatch.label
        XCTAssertTrue(there.contains(" ft") && there.contains("/mi"), "height and pace at that place: \(there)")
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
        shot("finished run")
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
        XCTAssertTrue(app.buttons["Collect your patch"].firstMatch.waitForExistence(timeout: 10), "reached the place, and no patch")
        sleep(2)
        shot("walked")
        let metres = app.staticTexts.allElementsBoundByIndex.map(\.label).compactMap { l in ["0.24", "0.25", "0.26"].contains(l) ? l : nil }
        XCTAssertFalse(metres.isEmpty, "400 m is 0.25 mi")
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7793, longitude: -122.4193))
    }

    /// Refused location, then allowed in Settings: the screen says what is wrong, and the recording starts by itself.
    /// It changes the simulator's permission, so it runs only when asked: TEST_RUNNER_PERMISSIONS=1.
    func testLocationRefusedThenAllowed() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PERMISSIONS"] == "1", "set TEST_RUNNER_PERMISSIONS=1")
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        app.launchArguments = ["-planfixture", "-notpro"]
        app.launch()
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 20)); ask.buttons.element(boundBy: ask.buttons.count - 1).tap()
        OutingTests.open(app)
        XCTAssertTrue(app.staticTexts["locationProblem"].waitForExistence(timeout: 5), "nothing says that location is off")
        app.staticTexts["Start trip"].firstMatch.press(forDuration: 1.2)
        shot("refused")
        XCTAssertFalse(app.buttons["finish"].waitForExistence(timeout: 3), "recording without location")
        XCTAssertTrue(app.buttons["Open Settings"].firstMatch.isHittable)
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
        XCTAssertTrue(app.buttons["finish"].firstMatch.waitForExistence(timeout: 20), "allowed after Start, and nothing is recorded")
        XCTAssertFalse(app.staticTexts["locationProblem"].exists)
        shot("allowed")
        OutingTests.finish(app)
    }
}
