import MapKit
import XCTest
@testable import Cursive

/// Discover sent people to "NEMA Sky Terrace", an apartment building's private roof that Apple Maps files as a scenic
/// view. These are real replies from Apple Maps (2026-12-21) around San Francisco, New York and Los Angeles.
final class AccessTests: XCTestCase {
    func open(_ name: String, _ kind: Kind = .view, _ category: MKPointOfInterestCategory? = .landmark, _ host: String? = nil) -> Bool {
        Access.open(name, kind: kind, category: category, host: host)
    }

    func testRoofsHomesAndHotelsAreHeldBack() {
        for name in ["NEMA Sky Terrace", "The Rooftop", "Hudson Terrace", "Skyline", "City Lights", "The Last House on Mulholland", "Gauler Twin Houses Landmark", "Vista Point Residences", "Top Of The World"] {
            XCTAssertFalse(open(name), name)
        }
        XCTAssertFalse(open("Hyatt Regency Jersey City Sundial", .view, .hotel))
        XCTAssertFalse(open("Skyline View Point", .view, .restaurant))
        XCTAssertFalse(open("Gramercy Park", .park, .park), "locked to key holders")
        XCTAssertFalse(open("Olympic Beach Club", .beach, .beach))
        XCTAssertFalse(open("Discover Outdoors", .trail, .hiking), "a shop filed under hiking")
    }

    func testPublicPlacesStay() {
        for name in ["Immigrant Point Overlook", "Hawk Hill", "Buena Vista Park Summit", "Calhoun Stairs & View", "Corona Heights Summit", "Grizzly Peak", "Eagle's Point", "49-Mile Scenic Drive"] {
            XCTAssertTrue(open(name), name)
        }
        XCTAssertTrue(open("Lapham Peak Observation Tower", .view, .landmark, "dnr.wi.gov"), "run by the state")
        XCTAssertTrue(open("City Terrace Park", .park, .park))
        XCTAssertTrue(open("High Line", .park, .park))
        XCTAssertTrue(open("Arroyo Terrace Trail", .trail, .hiking))
        XCTAssertTrue(open("Rodeo Beach", .beach, .beach))
        XCTAssertTrue(open("Andytown", .cafe, .cafe))
    }

    func testOpenStreetMapsAccessTagCounts() throws {
        let reply = #"{"elements":[{"type":"node","id":1,"lat":37.8,"lon":-122.4,"tags":{"tourism":"viewpoint","name":"Ranch View","access":"private"}},{"type":"node","id":2,"lat":37.8,"lon":-122.4,"tags":{"tourism":"viewpoint","name":"Hawk Hill"}},{"type":"node","id":3,"lat":37.8,"lon":-122.4,"tags":{"tourism":"viewpoint","name":"Salesforce Rooftop"}}]}"#
        XCTAssertEqual(try OSM.parse(Data(reply.utf8), from: CLLocation(latitude: 37.8, longitude: -122.4)).map(\.name), ["Hawk Hill"])
    }
}
