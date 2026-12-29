import XCTest

/// The foot of a page is paper (docs/gems.md, "White paper base"). The glass column this measured is gone: a picture now melts
/// into paper under the first words. What can go wrong at that spot is a picture, or a tint of the sky, that does not end: a
/// strip along the left margin, clear of every word, is paper from two thirds down to the buttons.
@MainActor final class GlassColumnTests: XCTestCase {
    func testDiscover() { column(FloatingBarTests.home, ready: "morning", foot: "Home") }
    func testPlace() { column(FloatingBarTests.peak + ["-screen", "place"], ready: "Plan it", foot: "Plan it") }
    func testSky() { column(FloatingBarTests.peak + ["-screen", "sky", "-minute", "720"], ready: "Use this time", foot: "Use this time") }

    private func column(_ args: [String], ready: String, foot: String) {
        let app = XCUIApplication(); app.launchArguments = args; app.launch()
        XCTAssertTrue(app.buttons[ready].firstMatch.waitForExistence(timeout: 30), "never showed \(ready)")
        // A page that slides in is there before it stands still.
        let sign = app.buttons[foot].firstMatch, until = Date.now + 5
        var x = CGFloat.infinity
        while sign.frame.minX != x, Date.now < until { x = sign.frame.minX; moment(0.4) }
        let screen = app.windows.firstMatch.frame, top = screen.height * 0.66, end = app.buttons[foot].firstMatch.frame.minY - 24
        XCTAssertGreaterThan(end - top, 60, "nothing left to look at above \(foot)")
        let share = Drawn(app, "the foot, \(ready)", in: self).paper(CGRect(x: 4, y: top, width: 10, height: end - top))
        XCTAssertGreaterThanOrEqual(share, 0.99, "\(ready): only \(share) of the margin is paper")
    }
}
