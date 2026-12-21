import XCTest
@testable import Cursive

/// Map pins: Inspiration Point Overlook, Napier Lane, Hibernia Beach and others showed one grey cloud-like picture
/// (their relief renders, alike at 44 pt). A pin shows a photograph, which always names its place (PhotoNameTests);
/// otherwise it is a plain pin.
final class MapPinTests: XCTestCase {
    func testOnlyAPhotographGoesOnAPin() {
        func shot(_ source: Shot.Source) -> Shot { Shot(file: "x.jpg", source: source, credit: nil, page: nil, colours: [], quality: 0.65) }
        XCTAssertNotNil(Shot.pin(shot(.commons)))
        XCTAssertNotNil(Shot.pin(shot(.lookAround)))
        XCTAssertNil(Shot.pin(shot(.terrain)), "the relief render is not a photo")
        XCTAssertNil(Shot.pin(nil))
    }

    /// No two pins touch at any zoom, every place is under exactly one pin, and zooming in parts them (audit 28).
    func testPinsNeverTouch() {
        let gems = [(37.7649, -122.4386), (37.7655, -122.4391), (37.7612, -122.4350), (37.8067, -122.4224), (37.7430, -122.4140)].enumerated().map { i, c in
            Gem(candidate: Candidate(id: "\(i)", name: "Place \(i)", kind: .view, metres: 0, latitude: c.0, longitude: c.1))
        }
        var counts: [Int] = []
        for scale in [500.0, 4_000, 20_000, 200_000] {
            func at(_ g: Gem) -> CGPoint { CGPoint(x: g.coordinate.longitude * scale, y: -g.coordinate.latitude * scale) }
            let pins = MapPins.groups(gems) { at($0) }
            XCTAssertEqual(pins.flatMap { $0 }.map(\.id).sorted(), gems.map(\.id))
            for (i, a) in pins.enumerated() { for b in pins[(i + 1)...] {
                XCTAssertGreaterThanOrEqual(hypot(at(a[0]).x - at(b[0]).x, at(a[0]).y - at(b[0]).y), MapPins.apart)
            } }
            counts.append(pins.count)
        }
        XCTAssertEqual(counts, counts.sorted()); XCTAssertEqual(counts.last, gems.count); XCTAssertLessThan(counts[0], gems.count)
    }
}
