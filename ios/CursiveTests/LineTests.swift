import XCTest
@testable import Cursive

/// The place page's sentence follows the time offered: east near sunrise, west near sunset, no direction otherwise.
final class LineTests: XCTestCase {
    func testDirectionFollowsTheTimeOffered() throws {
        let gem = Gem(candidate: Candidate(id: "p", name: "Mount Davidson", kind: .peak, metres: 5_400, latitude: 37.738, longitude: -122.4535, ele: 282))
        let day = Calendar.current.startOfDay(for: try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-21T20:00:00Z")))
        let rise = try XCTUnwrap(Sun.rise(on: day, lat: 37.738, lon: -122.4535)), set = try XCTUnwrap(Sun.set(on: day, lat: 37.738, lon: -122.4535))
        func line(_ at: Date?, _ chance: SkyCall.Chance = .fair) -> String { Line.why(gem, sky: SkyCall(chance: chance, hour: at, reason: "")) ?? "" }
        for minutes in [-50.0, 0, 50] {
            XCTAssertTrue(line(rise.addingTimeInterval(minutes * 60)).hasSuffix("Face east for the sunrise."), "\(minutes) min from sunrise")
            XCTAssertTrue(line(set.addingTimeInterval(minutes * 60)).hasSuffix("Face west for the sunset."), "\(minutes) min from sunset")
        }
        // Monday 3 pm, noon and no hour at all: no direction.
        for at in [day.addingTimeInterval(15 * 3600), day.addingTimeInterval(12 * 3600), nil] {
            let l = line(at); print("line: \(l)")
            for word in ["east", "west", "sunrise", "sunset"] { XCTAssertFalse(l.lowercased().contains(word), l) }
        }
        XCTAssertFalse(line(rise, .poor).contains("cloud"), "a poor chance still speaks of cloud")
        XCTAssertFalse((Line.why(gem, sky: nil) ?? "").contains("Face"))
    }
}
