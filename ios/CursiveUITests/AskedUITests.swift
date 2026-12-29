import XCTest

/// What comes from outside while something is open in the app: a start by Siri or the Action button, a tapped message. iOS shows
/// one thing at a time, so what is open closes first; only what is being recorded stays.
@MainActor final class AskedUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func open(_ more: [String]) -> XCUIApplication { Trip.open(Trip.places + ["-places", "0", "-health", "connected"] + more) }

    /// Over the price page, the page a workout is set up on, a day's pages and a tapped message.
    func testAStartOverWhateverIsOpen() {
        OutingTests.stand()
        for (name, there, args) in [("prices", "prices", ["-pro", "-screen", "pro"]), ("set up", "sport", ["-pro", "-tab", "Workouts"]), ("message", "This weekend", ["-pro", "-weekend", "4"])] {
            let app = open(args + ["-asks", "9"])
            XCTAssertTrue(app.descendants(matching: .any)[there].firstMatch.waitForExistence(timeout: 9), "\(name) is not open"); shot("asked over \(name)")
            XCTAssertTrue(app.buttons["Pause"].firstMatch.waitForExistence(timeout: 20), "nothing began over \(name)"); shot("begun over \(name)")
            app.terminate()
        }
    }

    /// The first run is over and its summary still open: the second one begins all the same.
    func testASecondStart() {
        OutingTests.stand()
        let app = open(["-pro", "-asks", "4,24"])
        XCTAssertTrue(app.buttons["Pause"].firstMatch.waitForExistence(timeout: 20), "the first did not begin")
        OutingTests.finish(app)
        XCTAssertTrue(app.buttons["Done"].firstMatch.waitForExistence(timeout: 10), "no summary"); shot("first over")
        XCTAssertTrue(app.buttons["Pause"].firstMatch.waitForExistence(timeout: 40), "the second start was lost"); shot("second")
    }

    /// A tapped message opens over the page a workout is set up on; while something is recorded it waits.
    func testAMessageOverTheSetUpPage() {
        let app = open(["-pro", "-tab", "Workouts", "-weekend", "4", "-taps", "9"])
        XCTAssertTrue(app.buttons["sport"].firstMatch.waitForExistence(timeout: 9)); shot("set up")
        XCTAssertTrue(app.buttons["sport"].firstMatch.waitForNonExistence(timeout: 15), "the message came under the page"); sleep(1); shot("message")
        XCTAssertTrue(app.staticTexts["This weekend"].firstMatch.waitForExistence(timeout: 5), "no message")
    }
}
