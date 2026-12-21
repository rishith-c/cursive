import XCTest

/// Seats are gone (Rishith's call): the builder has no Cars section and the ticket no "seats in … car" line.
@MainActor final class SeatsGoneTests: XCTestCase {
    static let peak = ["-open", "A peak above the clouds", "-osmfixture"]

    func testNoSeats() {
        for (screen, ready) in [("builder", "Make the plan"), ("ticket", "Invite friends")] {
            let app = XCUIApplication()
            app.launchArguments = Self.peak + ["-screen", screen]
            app.launch()
            XCTAssertTrue(app.descendants(matching: .any)[ready].firstMatch.waitForExistence(timeout: 240), "\(screen): never showed \(ready)")
            for _ in 0..<4 { app.swipeUp() }
            let words = NSPredicate(format: "label CONTAINS[c] 'seat' OR label ==[c] 'Cars'")
            XCTAssertEqual(app.staticTexts.matching(words).count, 0, "\(screen) still talks about seats or cars")
            app.terminate()
        }
    }
}
