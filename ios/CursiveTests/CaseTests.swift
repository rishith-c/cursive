import XCTest
@testable import Cursive

/// The cases on Home: as large as the room allows with the next one peeking, the lid clear only in the middle.
final class CaseTests: XCTestCase {
    func testCaseFillsTheRoomAndNoMore() {
        // Tall phones: the width decides, and the next case peeks.
        for w in [390.0, 402, 440] {
            let s = CaseMath.size(width: w, room: 700)
            XCTAssertEqual(s.width / w, 0.72, accuracy: 0.01)
            XCTAssertLessThan(w / 2 + s.width / 2 + CaseMath.gap, w - 8, "the next case does not peek at \(w)")
        }
        // A short one: the height decides.
        XCTAssertLessThanOrEqual(CaseMath.size(width: 375, room: 280).height, 280)
        XCTAssertEqual(CaseMath.focus(0), 1); XCTAssertEqual(CaseMath.focus(1), 0); XCTAssertEqual(CaseMath.focus(-1), 0)
    }
}
