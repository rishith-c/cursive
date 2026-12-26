import XCTest

/// The outing's card on the real Lock Screen and in the Dynamic Island of the simulator.
@MainActor final class LockScreenUITests: XCTestCase {
    private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    override func setUp() async throws { continueAfterFailure = false }
    override func tearDown() async throws { home.activate(); XCUIDevice.shared.press(.home) }

    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func open(_ fixture: String, real: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-outing", fixture, "-clock", "7:08"] + (real ? ["-real"] : [])
        app.terminate()   // one iOS started in the background, at a reinstall, would be kept
        app.launch(); sleep(8)
        // Under load a launch right after a terminate can come to nothing: once more.
        if app.state != .runningForeground { app.launch(); sleep(8) }
        XCTAssertEqual(app.state, .runningForeground, "the app did not open")
        return app
    }
    /// Locks the phone and lights the screen again.
    private func lock() {
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton")); sleep(2)
        XCUIDevice.shared.press(.home); sleep(2)
        for name in ["Allow", "Always Allow"] where home.buttons[name].firstMatch.exists { home.buttons[name].firstMatch.tap(); sleep(1) }   // iOS asks under the first cards
    }
    private func unlock() { XCUIDevice.shared.press(.home); sleep(1); XCUIDevice.shared.press(.home); sleep(1) }

    /// How long a tap on the card may take to reach the app. On a Mac running several simulators it took up to 10 s,
    /// and 16 s when iOS had to start the app first (simulator log, 2026-12-21).
    private let wait: TimeInterval = 30

    /// Pause, Resume and Finish on the Lock Screen act on the recording in the app.
    func testTheButtonsActOnTheRecording() {
        let app = open("live")
        lock()
        // The Live Activity can take a few seconds to reach the lock screen on a busy Mac: wait for it, then tap.
        XCTAssertTrue(home.buttons["Pause"].firstMatch.waitForExistence(timeout: wait), "no Live Activity on the lock screen")
        shot("lock-live")
        home.buttons["Pause"].firstMatch.tap(); sleep(2); shot("lock-paused")
        XCTAssertTrue(home.buttons["Resume"].firstMatch.waitForExistence(timeout: wait), "Pause did nothing")
        home.buttons["Resume"].firstMatch.tap()
        XCTAssertTrue(home.buttons["Pause"].firstMatch.waitForExistence(timeout: wait), "Resume did nothing")
        XCTAssertFalse(home.buttons["Finish"].firstMatch.exists, "Finish on a moving outing")
        home.buttons["Pause"].firstMatch.tap()
        XCTAssertTrue(home.buttons["Finish"].firstMatch.waitForExistence(timeout: wait)); home.buttons["Finish"].firstMatch.tap()
        XCTAssertTrue(home.buttons["Finish now"].firstMatch.waitForExistence(timeout: wait)); shot("lock-sure")
        sleep(8); shot("lock-sure-over")
        XCTAssertTrue(home.buttons["Finish"].firstMatch.exists, "one tap waits for ever")
        home.buttons["Finish"].firstMatch.tap()
        XCTAssertTrue(home.buttons["Finish now"].firstMatch.waitForExistence(timeout: wait)); home.buttons["Finish now"].firstMatch.tap(); sleep(2); shot("lock-finished")
        XCTAssertFalse(home.buttons["Resume"].firstMatch.exists, "the card outlived the outing")
        unlock(); app.activate(); sleep(3); shot("app-finished")
        XCTAssertFalse(app.buttons["finish"].firstMatch.exists, "still recording")
    }

    /// iOS ended the app: the card's buttons go on with the outing from disk or save it, moving and paused.
    func testTheButtonsAfterAKill() {
        // It works on the real store: an outing it leaves unfinished would greet every test after it.
        addTeardownBlock { @MainActor in
            let app = XCUIApplication(); app.terminate(); app.launchArguments += ["-noaccount"]; app.launch()
            if app.alerts["Unfinished outing"].waitForExistence(timeout: 8) { app.alerts.buttons["Save"].tap(); sleep(2) }
            app.terminate()
        }
        // Moving when killed: Pause stands it paused, Resume opens the app and goes on.
        var app = open("live", real: true)
        lock(); shot("before-kill")
        XCTAssertTrue(home.buttons["Pause"].firstMatch.waitForExistence(timeout: wait), "no card")
        app.terminate(); sleep(2); shot("killed-moving")
        XCTAssertTrue(home.buttons["Pause"].firstMatch.waitForExistence(timeout: wait), "the card went with the app")
        home.buttons["Pause"].firstMatch.tap()
        XCTAssertTrue(home.buttons["Resume"].firstMatch.waitForExistence(timeout: wait), "Pause after a kill did nothing"); shot("killed-paused")
        XCTAssertTrue(home.buttons["Finish"].firstMatch.exists, "no Finish on the paused card")
        home.buttons["Resume"].firstMatch.tap(); sleep(3)
        app = XCUIApplication()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15), "Resume after a kill did not open the app"); shot("killed-resumed")
        let on = app.buttons["finish"].firstMatch.waitForExistence(timeout: 10); shot("killed-resumed-later")
        XCTAssertTrue(on, "not on the outing")
        XCTAssertFalse(app.alerts["Unfinished outing"].exists, "the outing was not picked up")
        // Paused when killed: Finish twice saves it.
        lock(); shot("resumed-locked")
        XCTAssertTrue(home.buttons["Pause"].firstMatch.waitForExistence(timeout: wait), "no card after resuming"); home.buttons["Pause"].firstMatch.tap()
        let paused = home.buttons["Resume"].firstMatch.waitForExistence(timeout: wait); shot("resumed-paused")
        XCTAssertTrue(paused, "Pause after resuming did nothing")
        app.terminate(); sleep(2)
        XCTAssertTrue(home.buttons["Finish"].firstMatch.waitForExistence(timeout: wait), "the paused card went with the app")
        home.buttons["Finish"].firstMatch.tap()
        XCTAssertTrue(home.buttons["Finish now"].firstMatch.waitForExistence(timeout: wait), "Finish after a kill did nothing"); shot("killed-sure")
        home.buttons["Finish now"].firstMatch.tap()
        // The app must get the tap before it is opened again, or opening it ends the one iOS started for the tap.
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: home.buttons["Finish now"].firstMatch)
        _ = XCTWaiter.wait(for: [gone], timeout: wait); sleep(2); shot("killed-finished")
        XCTAssertFalse(home.buttons["Resume"].firstMatch.exists, "the card outlived the saved outing")
        unlock(); app = XCUIApplication(); app.launchArguments += ["-noaccount"]; app.launch(); sleep(4); shot("killed-after")
        XCTAssertFalse(app.alerts["Unfinished outing"].exists, "Finish did not save it")
    }

    /// Every state in every size, to look at.
    func testPictures() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PICTURES"] == "1", "Only pictures: run with TEST_RUNNER_PICTURES=1")
        for name in (ProcessInfo.processInfo.environment["NAMES"] ?? "live run paused runpaused arrived lost sea").split(separator: " ").map(String.init) {
            let app = open(name)
            if name == "lost" { sleep(20) }
            XCUIDevice.shared.press(.home); sleep(2); shot("\(name)-compact")
            home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.035)).press(forDuration: 1.2); sleep(1); shot("\(name)-expanded")
            XCUIDevice.shared.press(.home); sleep(1)
            lock(); shot("\(name)-lock")
            unlock(); app.terminate(); sleep(1); shot("\(name)-gone")
        }
    }
}
