import XCTest
@testable import Cursive

/// A photo must name its place (docs/how-it-works.md 3.8). The wrong ones are what Discover really showed on 2026-12-21.
final class PhotoNameTests: XCTestCase {
    func testTheWrongPhotosDiscoverShowed() {
        for (place, file) in [("Battery Bluff", "Standing guard over the bay.jpg"), ("Black Sands Beach", "Marin County, CA, USA - panoramio (18).jpg"),
                              ("Burlingame Beach Boardwalk", "Lighted trail at Robert E. Woolley State Park.jpg"), ("Calhoun Stairs & View", "San Francisco - panoramio (219).jpg"),
                              ("Clipper Cove Beach", "2013, Treasure Island Anchor, Bay Bridge West Span, San Francisco - panoramio.jpg"),
                              ("Golden Gate Beach", "Golden Gate Bridge from Crissy Park, San Francisco - panoramio (6).jpg"), ("Kirby Cove Beach", "Marin Headlands, CA - panoramio (4).jpg"),
                              ("Muir Beach", "Pacific coastline as seen from Muir Beach Overlook in January 2020.jpg"), ("Pacifica Esplanade", "Mussel Rock viewed from the beach of mussel rock beach park.jpg"),
                              ("Pacifica State Beach", "20070121 SF to Pacifica 18.jpg"), ("Thornton State Beach", "Cliff at Fort Funston.jpg"), ("West Bluff Picnic Area", "Golden Gate Bridge under fog - Chrissy Field.JPG"),
                              ("Buena Vista Park Summit", "At the base of Buena Vista Park (4427446351).jpg"), ("NEMA Sky Terrace", "Golden Gate Bridge Above the Fog from Battery Spencer.jpg"), ("Mount Livermore", "View from Angel Island towards Tiburon-Belvedere (9279158103).jpg")] {
            XCTAssertFalse(Photos.names("File:" + file, place: place), "\(place): \(file)")
        }
    }

    func testTheRightOnes() {
        for (place, file) in [("Albany Beach", "Albany Beach.jpg"), ("Aquatic Park Beach", "Aquatic Park Historic District-2.jpg"), ("Baker Beach", "Baker Beach 2025b.jpg"), ("Bernal Heights Park Trail", "Bernal Heights Park (4282938466).jpg"),
                              ("Crissy Field", "Crissy Field (2878780120).jpg"), ("Fort Funston Beach", "Fort Funston (128870979).jpeg"),
                              ("Rodeo Beach", "Rodeo Beach, Marin Headlands (October 2026).jpg"), ("Sharp Park Beach", "Sharp Park Beach 6 2018-06-18.jpg"), ("Tennessee Beach", "Tennessee beach (32577678737).jpg"),
                              ("San Bruno Mountain", "San Bruno Mountain Park (4442600140).jpg"), ("Twin Peaks", "View from Twin Peaks, San Francisco 2023-02-19 09.jpg")] {
            XCTAssertTrue(Photos.names("File:" + file, place: place), "\(place): \(file)")
        }
    }

    func testAHandPickedPhotoIsForItsOwnPlace() {
        XCTAssertNil(Curated.hero(name: "Muir Beach", lat: 37.8604, lon: -122.5757), "the overlook's photo is not the beach")
        XCTAssertNotNil(Curated.hero(name: "Muir Beach Overlook", lat: 37.8625, lon: -122.5866))
        XCTAssertNotNil(Curated.hero(name: "Corona Heights Summit", lat: 37.7652, lon: -122.4380))
        XCTAssertNil(Curated.hero(name: "NEMA Sky Terrace", lat: 37.7760, lon: -122.4180))
    }
}
