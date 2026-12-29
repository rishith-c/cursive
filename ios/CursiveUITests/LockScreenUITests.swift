import XCTest

/// The outing's card on the real Lock Screen and in the Dynamic Island of the simulator.
@MainActor final class LockScreenUITests: XCTestCase {
    private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    override func setUp() async throws { continueAfterFailure = false }
    override func tearDown() async throws { home.activate(); XCUIDevice.shared.press(.home) }

    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    /// A button of the card. "Finish" is not "Finish the outing", which wants the second tap.
    private func card(_ name: String) -> XCUIElement { home.buttons[name].firstMatch }
    private func open(_ fixture: String, real: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-noaccount", "-outing", fixture, "-clock", "7:08"] + (real ? ["-real"] : [])
        app.terminate()   // one iOS started in the background, at a reinstall, would be kept
        app.launch()
        // Under load a launch right after a terminate can come to nothing: once more.
        if !app.wait(for: .runningForeground, timeout: 10) { app.launch() }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), "the app did not open")
        XCTAssertTrue(app.buttons["Back"].firstMatch.waitForExistence(timeout: 30), "the outing is not on screen")
        // iOS shows the card only once the app has asked for it.
        sleep(3); return app
    }
    /// Locks the phone and lights the screen again.
    private func lock() {
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton")); sleep(2)
        XCUIDevice.shared.press(.home); sleep(1)
        for name in ["Allow", "Always Allow"] where card(name).waitForExistence(timeout: 1) { card(name).tap() }   // iOS asks under the first cards
    }
    private func unlock() { XCUIDevice.shared.press(.home); sleep(1); XCUIDevice.shared.press(.home); sleep(1) }
    private func finishTwice() {
        XCTAssertTrue(card("Finish").waitForExistence(timeout: wait), "no Finish on the paused card"); card("Finish").tap()
        XCTAssertTrue(card("Finish the outing").waitForExistence(timeout: wait), "Finish did nothing")
    }

    /// How long a tap on the card may take to reach the app. On a Mac running several simulators it took up to 10 s,
    /// and 16 s when iOS had to start the app first (simulator log, 2026-12-21).
    private let wait: TimeInterval = 30

    /// Pause and Resume on the Lock Screen act on the recording in the app, and a moving outing cannot be finished there.
    func testPauseAndResume() {
        _ = open("live"); lock()
        XCTAssertTrue(card("Pause").waitForExistence(timeout: wait), "no card on the Lock Screen"); shot("lock-live")
        XCTAssertGreaterThanOrEqual(min(card("Pause").frame.width, card("Pause").frame.height), 44, "Pause is no target")
        XCTAssertFalse(card("Finish").exists, "Finish on a moving outing")
        card("Pause").tap()
        XCTAssertTrue(card("Resume").waitForExistence(timeout: wait), "Pause did nothing"); shot("lock-paused")
        XCTAssertGreaterThanOrEqual(card("Finish").frame.height, 44, "Finish is no target")
        card("Resume").tap()
        XCTAssertTrue(card("Pause").waitForExistence(timeout: wait), "Resume did nothing"); XCTAssertFalse(card("Finish").exists, "Finish on a moving outing")
    }

    /// Finish wants a second tap, does not wait for it for ever, and then ends the recording in the app.
    func testFinishWantsASecondTap() {
        let app = open("paused"); lock(); finishTwice(); shot("lock-sure")
        XCTAssertTrue(card("Finish the outing").waitForNonExistence(timeout: 15), "one tap waits for ever"); XCTAssertTrue(card("Resume").exists, "one tap ended it")
        finishTwice(); card("Finish the outing").tap()
        XCTAssertTrue(card("Finish the outing").waitForNonExistence(timeout: wait)); XCTAssertTrue(card("Resume").waitForNonExistence(timeout: 5), "the card outlived the outing"); shot("lock-finished")
        unlock(); app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15)); shot("app-finished")
        for b in ["finish", "Resume", "Pause"] { XCTAssertTrue(app.buttons[b].firstMatch.waitForNonExistence(timeout: 10), "still recording: \(b)") }
    }

    /// No orange anywhere: not the way on the card's land, and not its icon.
    func testNoOrangeOnTheCard() {
        _ = open("live"); lock()
        let pause = card("Pause"); XCTAssertTrue(pause.waitForExistence(timeout: wait), "no card on the Lock Screen"); shot("lock colours")
        // The card is about 160 pt high, its button at the foot: this stays inside it.
        let screen = home.windows.firstMatch.frame, f = pause.frame, part = CGRect(x: 24, y: f.maxY - 130, width: screen.width - 48, height: 130)
        let cg = XCUIScreen.main.screenshot().image.cgImage!, k = CGFloat(cg.width) / screen.width
        let cut = cg.cropping(to: CGRect(x: part.minX * k, y: part.minY * k, width: part.width * k, height: part.height * k))!
        var bytes = [UInt8](repeating: 0, count: cut.width * cut.height * 4)
        CGContext(data: &bytes, width: cut.width, height: cut.height, bitsPerComponent: 8, bytesPerRow: cut.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.draw(cut, in: CGRect(x: 0, y: 0, width: cut.width, height: cut.height))
        // Strong, and between red and yellow.
        let orange = stride(from: 0, to: bytes.count, by: 4).count { i in
            let r = Double(bytes[i]), g = Double(bytes[i + 1]), b = Double(bytes[i + 2])
            return r > 128 && r > g && g > b && (r - b) / r > 0.55 && (g - b) / (r - b) > 0.15 && (g - b) / (r - b) < 0.7
        }
        XCTAssertLessThan(Double(orange) / Double(bytes.count / 4), 0.0005, "\(orange) orange pixels on the card")
    }

    /// iOS ended the app while it recorded: Pause on the card stands the outing paused, Resume opens the app and goes on.
    func testGoingOnAfterAKill() {
        cleanUp()
        var app = open("live", real: true); lock()
        XCTAssertTrue(card("Pause").waitForExistence(timeout: wait), "no card")
        app.terminate(); sleep(2); shot("killed-moving")
        XCTAssertTrue(card("Pause").waitForExistence(timeout: wait), "the card went with the app"); card("Pause").tap()
        XCTAssertTrue(card("Resume").waitForExistence(timeout: wait), "Pause after a kill did nothing"); shot("killed-paused")
        XCTAssertTrue(card("Finish").exists, "no Finish on the paused card"); card("Resume").tap()
        app = XCUIApplication()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "Resume after a kill did not open the app")
        // Pause is there only while an outing is on; the way to finish comes once it is paused.
        let on = app.buttons["Pause"].firstMatch.waitForExistence(timeout: 15); shot("killed-resumed")
        XCTAssertTrue(on, "not on the outing"); XCTAssertFalse(app.alerts["Unfinished outing"].exists, "the outing was not picked up")
    }

    /// Paused when iOS ended the app: Finish twice on the card saves the outing, and nothing asks about it afterwards.
    func testFinishingAfterAKill() {
        cleanUp()
        var app = open("paused", real: true); lock()
        XCTAssertTrue(card("Resume").waitForExistence(timeout: wait), "no card")
        app.terminate(); sleep(2); finishTwice(); shot("killed-sure"); card("Finish the outing").tap()
        // The app must get the tap before it is opened again, or opening it ends the one iOS started for the tap.
        XCTAssertTrue(card("Finish the outing").waitForNonExistence(timeout: wait)); sleep(2); shot("killed-finished")
        XCTAssertFalse(card("Resume").exists, "the card outlived the saved outing")
        unlock(); app = Trip.open(["-noaccount", "-osmfixture"])
        XCTAssertFalse(app.alerts["Unfinished outing"].waitForExistence(timeout: 5), "Finish did not save it"); shot("killed-after")
    }
    /// These work on the real store: an outing they leave unfinished would greet every test after them.
    private func cleanUp() {
        addTeardownBlock { @MainActor in
            let app = XCUIApplication(); app.terminate(); app.launchArguments = ["-noaccount", "-osmfixture"]; app.launch()
            if app.alerts["Unfinished outing"].waitForExistence(timeout: 8) { app.alerts.buttons["Save"].tap(); _ = app.alerts.firstMatch.waitForNonExistence(timeout: 5) }
            app.terminate()
        }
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
