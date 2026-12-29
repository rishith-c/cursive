import XCTest

/// Seats are gone (Rishith's call): neither making a plan nor its ticket says a word about seats or cars to share.
@MainActor final class SeatsGoneTests: XCTestCase {
    private func none(_ screen: String, ready: String) {
        var args = Trip.ticket; args[args.count - 1] = screen
        let app = Trip.open(args)
        XCTAssertTrue(app.buttons[ready].firstMatch.waitForExistence(timeout: 60), "\(screen): never showed \(ready)")
        // The whole page is in the tree, also what stands further down.
        let words = NSPredicate(format: "label MATCHES[c] '.*\\\\bseats?\\\\b.*' OR label ==[c] 'Cars'")
        XCTAssertEqual(app.descendants(matching: .any).matching(words).count, 0, "\(screen) still talks about seats or cars")
    }
    func testNoSeatsWhileMakingAPlan() { none("builder", ready: "Make plan") }
    func testNoSeatsOnTheTicket() { none("ticket", ready: "Invite friends") }
}
