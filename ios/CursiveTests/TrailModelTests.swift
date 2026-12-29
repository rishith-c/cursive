import CoreLocation
import XCTest
@testable import Cursive

/// A place's forecast, while pages are pushed over its own and come back.
@MainActor final class TrailModelTests: XCTestCase {
    private actor Slow: TrailSource {
        var calls = 0
        func weather(at place: CLLocationCoordinate2D, now: Date) async throws -> TrailWeather {
            calls += 1
            try await Task.sleep(for: .milliseconds(80))
            return TrailWeather(hours: [TrailHour(date: now, temp: 15, feels: 15, wind: 2, gust: 4, rain: 0, rainMM: 0, snowCM: 0, humidity: 0.5, uv: 3, visibility: 20_000, cloud: 0.1)])
        }
    }
    private let spot = CLLocationCoordinate2D(latitude: 37.93, longitude: -122.58)

    func testAPagePushedOverItDoesNotEndTheForecast() async {
        let model = TrailModel(), slow = Slow(), spot = spot
        let page = Task { await model.load(spot, from: slow) }
        try? await Task.sleep(for: .milliseconds(20)); page.cancel(); await page.value
        XCTAssertNotNil(model.weather, "it waits for ever")
    }
    func testComingBackKeepsIt() async {
        let model = TrailModel(), slow = Slow()
        await model.load(spot, from: slow); await model.load(spot, from: slow)
        let calls = await slow.calls
        XCTAssertEqual(calls, 1); XCTAssertNotNil(model.weather)
    }

    /// A storm warning of today stood beside "Good, dry and calm" on a page about Saturday.
    func testWarningsAreAboutTheTimeOfThePage() async {
        struct Stormy: TrailSource {
            func weather(at place: CLLocationCoordinate2D, now: Date) async throws -> TrailWeather {
                TrailWeather(hours: [TrailHour(date: now, temp: 9, feels: 7, wind: 9, gust: 20, rain: 0.9, rainMM: 3, snowCM: 0, humidity: 0.9, uv: 0, visibility: 9_000, cloud: 1)],
                             warnings: [TrailWarning(title: "Coastal Flood Warning", source: "National Weather Service", severe: false)])
            }
        }
        let model = TrailModel()
        await model.load(spot, from: Stormy())
        await model.measure(Legs(notices: ["Your route may be affected by High Wind Warning. Issued by National Weather Service.", "This route has tolls."]))
        XCTAssertEqual(model.warnings(for: Clock.now + 20 * 3_600).map(\.title), ["Coastal Flood Warning", "High Wind Warning"])
        XCTAssertEqual(model.warnings(for: nil).count, 2, "a page without a time is about now")
        XCTAssertEqual(model.warnings(for: Clock.now + 3_600, onTheWayOnly: true).map(\.title), ["High Wind Warning"])
        XCTAssertTrue(model.warnings(for: Clock.now + 4 * 86_400).isEmpty)
    }
}
