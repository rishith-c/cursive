import SwiftUI
import XCTest
@testable import Cursive

/// The first run's rule, its words for a day, and its three steps drawn on the smallest and largest iPhone at normal
/// and the largest text (pictures in /tmp/fr/sizes; the UI tests run only on the one simulator's size).
@MainActor final class FirstRunTests: XCTestCase {
    func testDueOnlyOnAFreshInstall() {
        XCTAssertTrue(FirstRunGate.due(done: false, locationDecided: false, placeKnown: false))
        XCTAssertFalse(FirstRunGate.due(done: true, locationDecided: false, placeKnown: false), "finished or skipped")
        XCTAssertFalse(FirstRunGate.due(done: false, locationDecided: true, placeKnown: false), "used before: location answered")
        XCTAssertFalse(FirstRunGate.due(done: false, locationDecided: false, placeKnown: true), "used before: a feed or a town")
    }

    func testDayWords() {
        let cal = Calendar.current, now = Date.now
        XCTAssertTrue(FirstRun.when(now).hasPrefix("Today at "))
        XCTAssertTrue(FirstRun.when(cal.date(byAdding: .day, value: 1, to: now)!).hasPrefix("Tomorrow at "))
        let later = cal.date(byAdding: .day, value: 3, to: now)!
        XCTAssertTrue(FirstRun.when(later).hasPrefix(later.formatted(.dateTime.weekday(.wide)) + " at "))
    }

    /// About a minute of windows and live sky; run alone with TEST_RUNNER_SIZES=1 (in the full suite it made the
    /// StoreKit tests' test App Store time out).
    func testDrawnOnSmallestAndLargestPhone() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIZES"] == "1", "set TEST_RUNNER_SIZES=1")
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { throw XCTSkip("no scene") }
        let finder = Finder()
        finder.feed = [Gem(candidate: Candidate(id: "t1", name: "East Peak", kind: .peak, metres: 22_000, latitude: 37.9293, longitude: -122.5776),
                           shot: SkyPhotos.sunset)]
        try FileManager.default.createDirectory(atPath: "/tmp/fr/sizes", withIntermediateDirectories: true)
        // iPhone SE (3rd generation) and iPhone 17 Pro Max, in points. The safe areas are this simulator's (47 top,
        // 34 bottom), not those phones' own.
        let phones: [(String, CGSize)] = [("se", CGSize(width: 375, height: 667)), ("promax", CGSize(width: 440, height: 956))]
        for (phone, size) in phones {
            for (text, type) in [("normal", DynamicTypeSize.large), ("largest", .accessibility5)] {
                for step in [FirstRun.Step.promise, .town, .place] {
                    let view = FirstRun(finder: finder, start: step) {}.dynamicTypeSize(type)
                    let host = UIHostingController(rootView: view)
                    let window = UIWindow(windowScene: scene)
                    window.frame = CGRect(origin: .zero, size: size)
                    window.rootViewController = host
                    window.isHidden = false
                    try await Task.sleep(for: .seconds(step == .promise ? 6 : 3))
                    let image = UIGraphicsImageRenderer(size: size).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
                    try image.pngData()!.write(to: URL(fileURLWithPath: "/tmp/fr/sizes/\(phone)-\(text)-\(step).png"))
                    // Nothing laid out past the screen's sides.
                    XCTAssertLessThanOrEqual(host.sizeThatFits(in: size).width, size.width + 0.5, "\(phone) \(text) \(step)")
                    window.isHidden = true
                }
            }
        }
    }
}
