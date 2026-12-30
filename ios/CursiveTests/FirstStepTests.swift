import XCTest
@testable import Cursive

/// Where the way in starts, for whoever has not paid. It went by the places near alone: someone who allowed location and
/// whose places never came saw the first page again at every start.
@MainActor final class FirstStepTests: XCTestCase {
    func testThePricesOnceTheyWereSeen() {
        XCTAssertEqual(FirstRunGate.first(.promise, back: false, seen: false), .promise, "a new phone")
        XCTAssertEqual(FirstRunGate.first(.promise, back: true, seen: false), .offer, "a feed or a town was kept")
        XCTAssertEqual(FirstRunGate.first(.promise, back: false, seen: true), .offer, "no place came, and they have been at the prices")
    }
    /// They paid from a friend's plan, and nobody asked them anything yet.
    func testAGuestWhoHasPaidGoesOnWithTheQuestions() {
        XCTAssertEqual(FirstRunGate.first(.taste, back: false, seen: true), .taste)
    }

    /// Kept on the phone, by the prices or by the end of the way in; and gone with "Start again".
    func testWhatIsKept() async {
        let d = UserDefaults.standard, keys = [FirstRunGate.key, FirstRunGate.pricesKey], before = keys.map(d.bool)
        defer { for (key, was) in zip(keys, before) { d.set(was, forKey: key) } }
        for key in keys { d.removeObject(forKey: key) }
        XCTAssertFalse(FirstRunGate.seen)
        for key in keys { d.set(true, forKey: key); XCTAssertTrue(FirstRunGate.seen, key); d.removeObject(forKey: key) }
    }
}
