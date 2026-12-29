import XCTest
@testable import Cursive

/// The Face ID lock. The phone's question is answered here: yes while it is turned on, no afterwards.
@MainActor final class LockTests: XCTestCase {
    private var lock = Lock(), owner = true
    private let now = ContinuousClock.now, mine = UUID()
    private func new() -> Lock { Lock { [unowned self] _ in owner } }
    override func setUp() async throws { lock = new(); owner = true; await lock.set(true); XCTAssertTrue(lock.on); XCTAssertFalse(lock.locked); owner = false }
    override func tearDown() async throws { lock.forget() }

    func testOnlyTheOwnerOpensAndEndsIt() async {
        await lock.set(false); XCTAssertTrue(lock.on, "turned off without a face")
        lock.phase(.background, recording: nil, at: now); lock.phase(.active, recording: nil, at: now + .seconds(61))
        await lock.open(); XCTAssertTrue(lock.locked, "open without a face")
        owner = true; for _ in 0..<20 where lock.locked { await lock.open(); await Task.yield() }; XCTAssertFalse(lock.locked)
        await lock.set(false); XCTAssertFalse(lock.on)
    }

    func testAMinuteAwayClosesIt() {
        lock.phase(.background, recording: nil, at: now); lock.phase(.active, recording: nil, at: now + .seconds(59)); XCTAssertFalse(lock.locked, "asked too soon")
        lock.phase(.background, recording: nil, at: now); lock.phase(.active, recording: nil, at: now + .seconds(61)); XCTAssertTrue(lock.locked, "open after a minute away")
    }
    func testAnOutingKeepsAnOpenAppOpen() {
        lock.phase(.background, recording: mine, at: now); lock.phase(.active, recording: mine, at: now + .seconds(7_200)); XCTAssertFalse(lock.locked)
        // The time of the outing is not counted once one was back.
        lock.phase(.background, recording: nil, at: now + .seconds(7_300)); lock.phase(.active, recording: nil, at: now + .seconds(7_310)); XCTAssertFalse(lock.locked)
    }
    /// Finished on the Lock Screen or the watch, with the phone in a pocket: closed before the last page is seen again.
    func testAnOutingThatEndedOutsideDoesNotKeepItOpen() {
        lock.phase(.background, recording: mine, at: now)
        lock.phase(.inactive, recording: nil, at: now + .seconds(3_599)); XCTAssertTrue(lock.locked, "the last page was open for a moment")
        lock.phase(.background, recording: mine, at: now); lock.phase(.active, recording: nil, at: now + .seconds(3_600)); XCTAssertTrue(lock.locked)
    }
    /// Anybody can say "Start a run with Cursive" to a phone that is not locked itself.
    func testSiriDoesNotOpenIt() {
        let closed = new(); XCTAssertTrue(closed.locked, "it starts closed")
        closed.phase(.active, recording: mine, at: now); XCTAssertTrue(closed.locked, "an outing opened it")
        closed.phase(.background, recording: mine, at: now); closed.phase(.active, recording: mine, at: now + .seconds(5)); XCTAssertTrue(closed.locked)
        closed.forget()
    }
    /// Siri's page can stay over the app until the outing it started is counted down: then the app comes back with one that
    /// was not there when it was left.
    func testAnOutingStartedMeanwhileDoesNotOpenIt() {
        lock.phase(.background, recording: nil, at: now); lock.phase(.active, recording: mine, at: now + .seconds(61)); XCTAssertTrue(lock.locked)
        let other = new(); other.phase(.background, recording: UUID(), at: now); other.phase(.active, recording: mine, at: now + .seconds(61)); XCTAssertTrue(other.locked, "another outing")
    }
}
