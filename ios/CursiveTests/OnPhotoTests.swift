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
}
