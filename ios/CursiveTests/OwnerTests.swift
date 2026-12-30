import LocalAuthentication
import XCTest
@testable import Cursive

/// What the phone asks its owner with, and the end of the lock Cursive had of its own.
@MainActor final class OwnerTests: XCTestCase {
    /// The page names the lock as the phone's own menu does.
    func testTheLockByThePhonesOwnName() {
        XCTAssertEqual(Owner.way(.faceID, nil), .face); XCTAssertEqual(Owner.way(.touchID, nil), .finger)
        XCTAssertEqual(Owner.way(.faceID, .biometryNotEnrolled), .code, "a phone that knows no face yet"); XCTAssertEqual(Owner.way(.touchID, .biometryNotEnrolled), .code)
        XCTAssertEqual(Owner.way(LABiometryType.none, .biometryNotAvailable), .code)
        XCTAssertEqual(Owner.way(.faceID, .passcodeNotSet), .face, "without a passcode the menu says the same")
        // Face ID is off for Cursive in Settings, or too many wrong faces were shown: the phone's lock is still that one.
        XCTAssertEqual(Owner.way(.faceID, .biometryNotAvailable), .face); XCTAssertEqual(Owner.way(.touchID, .biometryLockout), .finger)
        XCTAssertEqual([Owner.Way.face, .finger, .code].map(\.lock), ["Require Face ID", "Require Touch ID", "Require Passcode"])
    }
    /// Whoever had the old lock on hears once that it is gone; whoever had not, never.
    func testTheFormerLockIsToldOnce() throws {
        let suite = "test " + UUID().uuidString, d = try XCTUnwrap(UserDefaults(suiteName: suite)); defer { d.removePersistentDomain(forName: suite) }
        XCTAssertFalse(FormerLock.wasOn(d)); d.set(false, forKey: "faceLock"); XCTAssertFalse(FormerLock.wasOn(d), "turned off before")
        d.set(true, forKey: "faceLock"); XCTAssertTrue(FormerLock.wasOn(d)); FormerLock.told(d)
        XCTAssertFalse(FormerLock.wasOn(d), "told twice"); XCTAssertNil(d.object(forKey: "faceLock"))
    }
}
