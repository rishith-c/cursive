import XCTest

/// The outing's card on the real Lock Screen and in the Dynamic Island of the simulator.
@MainActor final class LockScreenUITests: XCTestCase {
    private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    override func setUp() async throws { continueAfterFailure = false }
    override func tearDown() async throws { home.activate(); XCUIDevice.shared.press(.home) }

    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func open(_ fixture: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-outing", fixture, "-clock", "7:08"]
        app.launch(); sleep(8)
        return app
    }
    /// Locks the phone and lights the screen again.
    private func lock() {
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton")); sleep(2)
        XCUIDevice.shared.press(.home); sleep(2)
        for name in ["Allow", "Always Allow"] where home.buttons[name].firstMatch.exists { home.buttons[name].firstMatch.tap(); sleep(1) }   // iOS asks under the first cards
    }
    private func unlock() { XCUIDevice.shared.press(.home); sleep(1); XCUIDevice.shared.press(.home); sleep(1) }

    /// Pause, Resume and Finish on the Lock Screen act on the recording in the app.
    func testTheButtonsActOnTheRecording() {
        let app = open("live")
        lock(); shot("lock-live")
        home.buttons["Pause"].firstMatch.tap(); sleep(2); shot("lock-paused")
        XCTAssertTrue(home.buttons["Resume"].firstMatch.waitForExistence(timeout: 5), "Pause did nothing")
        home.buttons["Resume"].firstMatch.tap()
        XCTAssertTrue(home.buttons["Pause"].firstMatch.waitForExistence(timeout: 5), "Resume did nothing")
        XCTAssertFalse(home.buttons["Finish"].firstMatch.exists, "Finish on a moving outing")
        home.buttons["Pause"].firstMatch.tap()
        XCTAssertTrue(home.buttons["Finish"].firstMatch.waitForExistence(timeout: 5)); home.buttons["Finish"].firstMatch.tap()
        XCTAssertTrue(home.buttons["Finish now"].firstMatch.waitForExistence(timeout: 5)); shot("lock-sure")
        sleep(8); shot("lock-sure-over")
        XCTAssertTrue(home.buttons["Finish"].firstMatch.exists, "one tap waits for ever")
        home.buttons["Finish"].firstMatch.tap()
        XCTAssertTrue(home.buttons["Finish now"].firstMatch.waitForExistence(timeout: 5)); home.buttons["Finish now"].firstMatch.tap(); sleep(2); shot("lock-finished")
        XCTAssertFalse(home.buttons["Resume"].firstMatch.exists, "the card outlived the outing")
        unlock(); app.activate(); sleep(3); shot("app-finished")
        XCTAssertFalse(app.buttons["finish"].firstMatch.exists, "still recording")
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
