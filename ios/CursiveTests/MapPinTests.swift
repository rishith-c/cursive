import XCTest
@testable import Cursive

/// Map pins: Inspiration Point Overlook, Napier Lane, Hibernia Beach and others showed one grey cloud-like picture
/// (their relief renders, alike at 44 pt), and NEMA Sky Terrace the Golden Gate in fog, a scenic file from the area.
/// A pin shows a photo only when it is a picture of that place; otherwise it is a plain pin.
final class MapPinTests: XCTestCase {
    func shot(_ source: Shot.Source, _ credit: String, _ page: String?) -> Shot {
        Shot(file: "x.jpg", source: source, credit: credit, page: page.flatMap(URL.init(string:)), colours: [], quality: 0.65)
    }

    func testOnlyAPictureOfThePlaceGoesOnItsPin() {
        let named = shot(.commons, "Photo: a, CC BY-SA 4.0, Wikimedia Commons", "https://commons.wikimedia.org/wiki/File:Aquatic_Park_Historic_District-2.jpg")
        XCTAssertNotNil(Shot.pin(named, name: "Aquatic Park Beach", lat: 37.806, lon: -122.422))
        let scenic = shot(.commons, "Photo: b, CC BY 2.0, Wikimedia Commons", "https://commons.wikimedia.org/wiki/File:Golden_Gate_Bridge_under_fog_-_Chrissy_Field.JPG")
        XCTAssertNil(Shot.pin(scenic, name: "NEMA Sky Terrace", lat: 37.776, lon: -122.418), "a scenic file from the area is not this place")
        let near = shot(.commons, "Nearby: Battery Spencer. Photo: c, CC BY 4.0, Wikimedia Commons", "https://commons.wikimedia.org/wiki/File:Golden_Gate_Bridge_Above_the_Fog_from_Battery_Spencer.jpg")
        XCTAssertNil(Shot.pin(near, name: "Hibernia Beach", lat: 37.762, lon: -122.435), "a nearby place's photo stands in")
        XCTAssertNil(Shot.pin(shot(.terrain, "Relief", nil), name: "Napier Lane", lat: 37.801, lon: -122.404), "the relief render is not a photo")
        XCTAssertNotNil(Shot.pin(shot(.lookAround, "Apple Look Around", nil), name: "Sightglass", lat: 37.777, lon: -122.408))
        XCTAssertNil(Shot.pin(nil, name: "Anywhere", lat: 0, lon: 0))
    }
}
