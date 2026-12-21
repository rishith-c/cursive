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
}
