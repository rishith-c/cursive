import CoreLocation
import XCTest
@testable import Cursive

/// Discover sent people to "NEMA Sky Terrace", an apartment building's private roof that Apple Maps files as a scenic
/// view. These are real replies from Apple Maps (2026-12-21) around San Francisco, New York and Los Angeles.
final class AccessTests: XCTestCase {
    func testRoofsHomesAndHotelsAreHeldBack() {
        for name in ["NEMA Sky Terrace", "The Rooftop", "Hudson Terrace", "The Last House on Mulholland", "Gauler Twin Houses Landmark", "Vista Point Residences"] {
            XCTAssertTrue(Access.closed(name, kind: .view), name)
        }
        XCTAssertTrue(Access.closed("Gramercy Park", kind: .park), "locked to key holders")
        XCTAssertTrue(Access.closed("Olympic Beach Club", kind: .beach))
    }

    func testPublicPlacesStay() {
        for name in ["Immigrant Point Overlook", "Hawk Hill", "Buena Vista Park Summit", "Calhoun Stairs & View", "Corona Heights Summit", "Grizzly Peak", "Eagle's Point", "49-Mile Scenic Drive"] {
            XCTAssertFalse(Access.closed(name, kind: .view), name)
        }
        for (name, kind) in [("City Terrace Park", Kind.park), ("High Line", .park), ("Arroyo Terrace Trail", .trail), ("Rodeo Beach", .beach)] { XCTAssertFalse(Access.closed(name, kind: kind), name) }
    }

    func testOpenStreetMapsAccessTagCounts() throws {
        let reply = #"{"elements":[{"type":"node","id":1,"lat":37.8,"lon":-122.4,"tags":{"tourism":"viewpoint","name":"Ranch View","access":"private"}},{"type":"node","id":2,"lat":37.8,"lon":-122.4,"tags":{"tourism":"viewpoint","name":"Hawk Hill"}},{"type":"node","id":3,"lat":37.8,"lon":-122.4,"tags":{"tourism":"viewpoint","name":"Salesforce Rooftop"}}]}"#
        XCTAssertEqual(try OSM.parse(Data(reply.utf8), from: CLLocation(latitude: 37.8, longitude: -122.4)).map(\.name), ["Hawk Hill"])
    }
}
