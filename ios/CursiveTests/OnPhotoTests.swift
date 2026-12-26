import XCTest
@testable import Cursive

/// The veil behind a line on a sharp photo: ink reads at 7:1 on any ground, with no more paper than that takes.
final class OnPhotoTests: XCTestCase {
    func testTheVeilIsEnoughAndNoMore() {
        for ground in stride(from: 0.0, through: 1.0, by: 0.005) {
            let a = OnPhoto.veil([ground, 1])
            XCTAssertGreaterThanOrEqual(OnPhoto.ratio(OnPhoto.veiled(ground, a), OnPhoto.ink), OnPhoto.target - 0.01, "ground \(ground)")
            if a > 0 { XCTAssertLessThan(OnPhoto.ratio(OnPhoto.veiled(ground, a - 0.01), OnPhoto.ink), OnPhoto.target, "ground \(ground): more paper than it needs") }
        }
        XCTAssertEqual(OnPhoto.veil([0.6, 0.9]), 0); XCTAssertEqual(OnPhoto.veil([]), 0)
    }
}
