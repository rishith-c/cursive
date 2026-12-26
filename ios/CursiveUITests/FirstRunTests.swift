import CoreLocation
import XCTest

/// The first run (opening 2, 2026-12-23) on a fresh start: no system question before "Use my
/// location"; location allowed, refused, or allowed but silent each end on a real place near (fixture places, made-up
/// sky); finished or skipped, it never comes back. TEST_RUNNER_PERMISSIONS=1 runs them; TEST_RUNNER_BIG=1 at the
/// largest text. Afterwards location is left undecided: `xcrun simctl privacy <id> grant location <bundle>` before tests
/// that expect it allowed. Pictures go to
/// TEST_RUNNER_SHOTS, else /tmp/fr. The silent case needs the simulator's location cleared first (`xcrun simctl location <id> clear`).
@MainActor final class FirstRunTests: XCTestCase {
    static let big = ProcessInfo.processInfo.environment["BIG"] == "1"
    static let fresh = ["-firstrun", "-firstrunreset", "-fresh", "-osmfixture", "-skyfixture", "good"]
        + (big ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : [])
    let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    /// They reset the simulator's location permission, so they run only when asked: TEST_RUNNER_PERMISSIONS=1.
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PERMISSIONS"] == "1", "set TEST_RUNNER_PERMISSIONS=1")
        continueAfterFailure = false
    }

    /// Leaves the simulator as the other tests expect it: location allowed, the first run not finished, Skip's hold on
    /// location gone, and no question left over.
    override func tearDown() {
        guard ProcessInfo.processInfo.environment["PERMISSIONS"] == "1" else { return }
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        app.launchArguments = ["-firstrunreset", "-osmfixture"]
        app.launch()
        let ask = system.alerts.firstMatch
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

    /// Nothing from iOS on screen for a while.
    private func noQuestion(_ where_: String, for seconds: Double = 2) {
        XCTAssertFalse(system.alerts.firstMatch.waitForExistence(timeout: seconds), "iOS asked something on \(where_)")
    }

    private func answer(_ prefix: String) {
        let ask = system.alerts.firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 10), "iOS did not ask for location")
        ask.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch.tap()
    }

    /// Steps one and two, with no question from iOS on either; returns when "Use my location" has been tapped.
    private func toLocation(_ app: XCUIApplication, _ name: String) {
        XCTAssertTrue(app.descendants(matching: .any)["firstRun.promise"].waitForExistence(timeout: 15), "no first run")
        noQuestion("the first step")
        shoot("\(name)-1-promise")
        toTown(app, name)
        noQuestion("Where are you?", for: 1)
        shoot("\(name)-2-town")
        app.buttons["Use my location"].tap()
    }

    /// Through the cloud and past what they would get up for.
    private func toTown(_ app: XCUIApplication, _ name: String) {
        sleep(2) // the land
        if Self.big { app.buttons["Climb"].tap() } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)))
        }
        let next = app.buttons["Find my morning"]
        XCTAssertTrue(next.waitForExistence(timeout: 5), "the climb did not end above the cloud")
        sleep(2)
        shoot("\(name)-1b-above")
        next.tap()
        let liked = app.buttons["Standing above the clouds"]
        XCTAssertTrue(liked.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Surprise me"].exists)
        liked.tap()
        XCTAssertTrue(liked.isSelected)
        sleep(1)
        shoot("\(name)-1c-taste")
        app.buttons["Next"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["firstRun.town"].waitForExistence(timeout: 5))
        sleep(1)
    }

    private func place(_ app: XCUIApplication, _ name: String, started: Date, taps: Int) {
        XCTAssertTrue(app.descendants(matching: .any)["firstRun.placeName"].waitForExistence(timeout: 30), "no place")
        let took = Date.now.timeIntervalSince(started)
        print("FIRSTRUN \(name): first place after \(String(format: "%.1f", took)) s and \(taps) taps: \(app.descendants(matching: .any)["firstRun.placeName"].label)")
        XCTAssertTrue(app.descendants(matching: .any)["firstRun.hour"].waitForExistence(timeout: 15), "no hour")
        sleep(8) // the cloud opens, and the leave time
        shoot("\(name)-3-place")
        if name == "allowed" {
            XCTAssertLessThan(took, 40)
            noQuestion("the place, before it is asked for", for: 1)
            app.buttons["Tell me the evening before"].tap()
            let ask = system.alerts.firstMatch
            if ask.waitForExistence(timeout: 5) { ask.buttons["Allow"].tap() } // iOS asks only once for each install
            XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 10), "no way on after the answer")
            sleep(1)
            shoot("\(name)-3b-watched")
            app.buttons["Continue"].tap()
        } else { app.buttons["Not now"].tap() }
        XCTAssertTrue(app.staticTexts["Cursive Pro"].waitForExistence(timeout: 5), "no Pro at the end")
        sleep(2)
        shoot("\(name)-3c-pro")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["firstRun.place"].waitForNonExistence(timeout: 5))
        shoot("\(name)-4-discover")
    }

    func testAllowed() {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7749, longitude: -122.4194))
        let app = start(), started = Date.now
        toLocation(app, "allowed")
        answer("Allow While")
        place(app, "allowed", started: started, taps: 3)
        // Finished: never again, even with nothing else known.
        app.terminate()
        let again = start(["-firstrun", "-fresh", "-osmfixture"], reset: false)
        XCTAssertFalse(again.descendants(matching: .any)["firstRun.promise"].waitForExistence(timeout: 6), "the first run came back")
    }

    func testRefused() {
        let app = start(), started = Date.now
        toLocation(app, "refused")
        answer("Don")
        XCTAssertTrue(app.descendants(matching: .any)["firstRun.line"].waitForExistence(timeout: 10), "no word after refusing")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the town field is not ready")
        sleep(1) // the page scrolls the field above the keyboard
        let field = app.descendants(matching: .any)["firstRun.townField"]
        XCTAssertLessThan(field.frame.maxY, app.keyboards.firstMatch.frame.minY, "the keyboard covers the town field")
        shoot("refused-2-town-typing")
        app.typeText("Oakland\n")
        place(app, "refused", started: started, taps: 4)
    }

    /// Allowed, but no new fix comes: the phone's last place known if it has one (the simulator keeps one), else
    /// the town field, ready. Either way a place, never a wait without end.
    func testSilent() {
        let app = start(), started = Date.now
        toLocation(app, "silent")
        answer("Allow While")
        let line = app.descendants(matching: .any)["firstRun.line"], name = app.descendants(matching: .any)["firstRun.placeName"]
        let deadline = Date.now + 20
        while !line.exists, !name.exists, Date.now < deadline { usleep(200_000) }
        XCTAssertTrue(line.exists || name.exists, "nothing 20 s after allowing")
        if line.exists {
            print("FIRSTRUN silent: no place known, asked for a town")
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the town field is not ready")
        sleep(1) // the page scrolls the field above the keyboard
        let field = app.descendants(matching: .any)["firstRun.townField"]
        XCTAssertLessThan(field.frame.maxY, app.keyboards.firstMatch.frame.minY, "the keyboard covers the town field")
            shoot("silent-2-town-typing")
            app.typeText("Oakland\n")
            place(app, "silent", started: started, taps: 4)
        } else {
            print("FIRSTRUN silent: the last place known was used")
            place(app, "silent", started: started, taps: 3)
        }
    }

    /// No places to be had (a build without Backend.xcconfig; offline takes the same path but is not run here): one
    /// sentence and Try again, and Skip still goes on into the app. Skipped where the build has a backend.
    func testNoBackend() throws {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7749, longitude: -122.4194))
        let app = start(FirstRunTests.fresh.filter { $0 != "-osmfixture" })
        toLocation(app, "noplaces")
        answer("Allow While")
        let line = app.descendants(matching: .any)["firstRun.line"], name = app.descendants(matching: .any)["firstRun.placeName"]
        let deadline = Date.now + 30
        while !line.exists, !name.exists, Date.now < deadline { usleep(200_000) }
        if name.exists { throw XCTSkip("this build has a backend: real places came") }
        XCTAssertTrue(line.exists, "no word when no places came")
        print("FIRSTRUN noplaces: \(line.label)")
        shoot("noplaces-3-place")
        app.buttons["Try again"].tap()
        XCTAssertTrue(line.waitForExistence(timeout: 30))
        app.buttons["Skip"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["firstRun.place"].waitForNonExistence(timeout: 5))
        shoot("noplaces-4-discover")
    }

    /// After Skip, Use my location asks iOS; refused, a line to Settings instead, and the field ready, clear of the bar.
    func testWayBackRefused() {
        let app = start()
        XCTAssertTrue(app.descendants(matching: .any)["firstRun.promise"].waitForExistence(timeout: 15))
        app.buttons["Skip"].tap()
        let use = app.buttons["Use my location"]
        XCTAssertTrue(use.waitForExistence(timeout: 10), "no way back to location")
        use.tap()
        answer("Don")
        XCTAssertTrue(app.buttons["Turn on location"].waitForExistence(timeout: 10), "no line to Settings")
        XCTAssertFalse(use.exists, "Use my location after iOS's answer")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the town field is not ready")
        sleep(1)
        let bar = app.descendants(matching: .any)["tabBar"].firstMatch
        XCTAssertLessThanOrEqual(app.descendants(matching: .any)["field"].firstMatch.frame.maxY, bar.frame.minY, "the field sits under the tab bar")
        shoot("wayback-refused")
    }

    /// A typed town with no connection: said so, the town kept, Try again. Then Use my location, allowed: places.
    func testOfflineTown() {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7749, longitude: -122.4194))
        let app = start(FirstRunTests.fresh + ["-offline"])
        XCTAssertTrue(app.descendants(matching: .any)["firstRun.promise"].waitForExistence(timeout: 15))
        app.buttons["Skip"].tap()
        let field = app.descendants(matching: .any)["field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        app.typeText("Oakland\n")
        let line = app.descendants(matching: .any)["townLine"]
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'There is no connection'")).firstMatch.waitForExistence(timeout: 10), "not said: no connection")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'not found'")).firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "value == 'Oakland'")).firstMatch.exists, "the town typed is gone")
        XCTAssertTrue(app.buttons["Try again"].exists, "no Try again")
        let bar = app.descendants(matching: .any)["tabBar"].firstMatch
        XCTAssertLessThanOrEqual(line.frame.maxY, bar.frame.minY, "the line sits under the tab bar")
        shoot("offline-town")
        app.buttons["Try again"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'There is no connection'")).firstMatch.waitForExistence(timeout: 10))
        app.buttons["Use my location"].tap()
        answer("Allow While")
        XCTAssertTrue(app.staticTexts["Today's gem"].waitForExistence(timeout: 30), "no places after allowing")
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "value == 'Oakland'")).firstMatch.exists, "the town is left in the wish field")
        shoot("offline-town-located")
    }

    /// The same in the first run's town step.
    func testOfflineFirstRun() {
        let app = start(FirstRunTests.fresh + ["-offline"])
        XCTAssertTrue(app.descendants(matching: .any)["firstRun.promise"].waitForExistence(timeout: 15))
        toTown(app, "offline")
        let field = app.descendants(matching: .any)["firstRun.townField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        app.typeText("Oakland\n")
        let line = app.descendants(matching: .any)["firstRun.line"]
        XCTAssertTrue(line.waitForExistence(timeout: 10), "no word for the town")
        XCTAssertTrue(line.label.hasPrefix("There is no connection"), line.label)
        XCTAssertEqual(field.value as? String, "Oakland", "the town typed is gone")
        XCTAssertTrue(app.buttons["Try again"].exists, "no Try again")
        noQuestion("the town step offline", for: 1)
        shoot("offline-firstrun")
    }

    /// Skip at once: into the app with no question from iOS, and the first run never comes back.
    func testSkip() {
        let app = start()
        XCTAssertTrue(app.descendants(matching: .any)["firstRun.promise"].waitForExistence(timeout: 15))
        app.buttons["Skip"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["firstRun.promise"].waitForNonExistence(timeout: 5))
        noQuestion("Discover after Skip", for: 6)
        // The town line, clear of the tab bar, with its way back to location; iOS asks only on that tap.
        let line = app.descendants(matching: .any)["townLine"]
        XCTAssertTrue(line.waitForExistence(timeout: 10), "no town line after Skip")
        XCTAssertTrue(app.buttons["Use my location"].exists, "no way back to location")
        let bar = app.descendants(matching: .any)["tabBar"].firstMatch
        XCTAssertLessThanOrEqual(line.frame.maxY, bar.frame.minY, "the town line sits under the tab bar")
        shoot("skip-discover")
        app.terminate()
        let again = start(["-firstrun", "-osmfixture"], reset: false)
        XCTAssertFalse(again.descendants(matching: .any)["firstRun.promise"].waitForExistence(timeout: 6), "the first run came back")
        noQuestion("the next start after Skip", for: 4)
    }
}
