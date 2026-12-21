import CoreLocation
import XCTest
@testable import Cursive

/// Renders the relief model of East Peak to files for a look (not a pass/fail on the picture).
final class ReliefRenderTests: XCTestCase {
    @MainActor func testRenderEastPeak() async throws {
        let out = ProcessInfo.processInfo.environment["RELIEF_OUT"] ?? NSTemporaryDirectory()
        let peak = CLLocationCoordinate2D(latitude: 37.9293, longitude: -122.5776)
        let grid = try await Relief.grid(around: peak)
        XCTAssertGreaterThan(grid.high - grid.low, 500, "Mount Tamalpais rises over 500 m in 6 km")
        let dawn = Date(timeIntervalSince1970: 1_797_779_000) // a December morning, 7:43 in California
        for (name, verdict) in [("none", nil), ("good", SkyCall.Chance.good), ("poor", .poor)] as [(String, SkyCall.Chance?)] {
            var m = SkyMoment.at(dawn, lat: peak.latitude, lon: peak.longitude, hours: [], relief: nil)
            m.verdict = verdict; m.low = verdict == nil ? nil : 0.9
            let t0 = Date()
            let model = try await TerrainModel(grid: grid, summit: peak)
            model.apply(m, animated: false)
            let t1 = Date()
            let image = try await model.image(size: CGSize(width: 600, height: 750))
            print("relief \(name): model \(t1.timeIntervalSince(t0)) s, render \(Date().timeIntervalSince(t1)) s")
            try image.pngData()!.write(to: URL(fileURLWithPath: out).appending(path: "relief-\(name).png"))
        }
        // The card still: navy set, framed down onto the land; it must read as a picture.
        let card = try await TerrainModel(grid: grid, summit: peak, skin: .navy)
        card.frameForCard()
        let still = try await card.image(size: CGSize(width: 600, height: 750))
        try still.pngData()!.write(to: URL(fileURLWithPath: out).appending(path: "relief-card.png"))
        XCTAssertTrue(GemFinder.reads(still.cgImage!), "the card relief has enough light and shade")
    }
}
