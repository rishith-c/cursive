import XCTest
@testable import Cursive

/// Type on the Sky screen's photo reads at 4.5:1 or better at night, at noon and at sunset, for photos from dark to
/// bright: ink where the dimmed photo allows ink, otherwise white over just enough dimming.
final class OnPhotoTests: XCTestCase {
    func testTypeOnThePhotoReadsAtEveryHour() {
        let f = ISO8601DateFormatter()
        let hours = ["night": "2026-06-21T08:10:00Z", "noon": "2026-06-21T20:11:00Z", "sunset": "2026-06-22T03:35:00Z"]
        for (name, when) in hours {
            let dim = SkyMoment.at(f.date(from: when)!, lat: 37.7749, lon: -122.4194, hours: [], relief: nil).grade.dim
            for ground in [0.01, 0.05, 0.12, 0.18, 0.22, 0.3, 0.5, 0.8, 0.95] {
                let behind = OnPhoto.dimmed(ground, dim)
                let c = OnPhoto.pick([behind])
                let ratio = c.white ? OnPhoto.ratio(OnPhoto.dimmed(behind, c.dim), 1) : OnPhoto.ratio(behind, OnPhoto.ink)
                XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(name), photo luminance \(ground): \(c.white ? "white" : "ink") at \(ratio)")
            }
            print("on photo \(name): dim \(dim), white over a 0.05 photo: \(OnPhoto.pick([OnPhoto.dimmed(0.05, dim)]).white)")
        }
    }

    /// Over a real photo the Sky screen never lays more than 0.15 of black: no wash over a photo (A14).
    func testNoWashOverAPhoto() {
        for ground in stride(from: 0.0, through: 1.0, by: 0.01) { XCTAssertLessThanOrEqual(OnPhoto.pick([ground], maxDim: 0.15).dim, 0.15) }
    }

    /// The place line on a bundled photo: lightened or dimmed by at most 0.10, 7:1 where that reaches it, never under
    /// 4.5:1 (else the photo starts below the line), and the least overlay that does it.
    func testPhotoFitKeepsTheCapAndTheFloor() {
        for ground in stride(from: 0.0, through: 1.0, by: 0.005) {
            guard let f = OnPhoto.fit([ground], cap: 0.10, target: 7, floor: 4.5) else {
                // Nothing within the cap reads at 4.5:1: a mid grey, where neither ink nor white is far enough away.
                XCTAssertLessThan(max(OnPhoto.ratio(ground, OnPhoto.ink), OnPhoto.ratio(ground, 1)), 4.5, "ground \(ground)")
                continue
            }
            XCTAssertLessThanOrEqual(f.amount, 0.10 + 1e-9, "ground \(ground)")
            XCTAssertGreaterThanOrEqual(f.ratio, 4.5, "ground \(ground)")
            if f.ratio < 7 { XCTAssertEqual(f.amount, 0.10, accuracy: 1e-9, "ground \(ground): stopped short of the cap under 7:1") }
            if f.amount > 0, f.ratio >= 7, let less = OnPhoto.fit([ground], cap: max(0, f.amount - 0.01), target: 7, floor: 0) {
                XCTAssertLessThan(less.ratio, 7, "ground \(ground): \(f.amount) is more overlay than 7:1 needs")
            }
        }
    }
}
