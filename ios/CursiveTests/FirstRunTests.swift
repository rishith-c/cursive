import SwiftUI
import XCTest
@testable import Cursive

/// The way in's rule, its words for a day, and its steps and prices drawn on the smallest and largest iPhone at normal
/// and the largest text (pictures in /tmp/fr/sizes; the UI tests run only on the one simulator's size).
@MainActor final class FirstRunTests: XCTestCase {
    func testDueOnlyOnAFreshInstall() {
        XCTAssertTrue(FirstRunGate.due(done: false, locationDecided: false, placeKnown: false))
        XCTAssertFalse(FirstRunGate.due(done: true, locationDecided: false, placeKnown: false), "finished")
        XCTAssertFalse(FirstRunGate.due(done: false, locationDecided: true, placeKnown: false), "used before: location answered")
        XCTAssertFalse(FirstRunGate.due(done: false, locationDecided: false, placeKnown: true), "used before: a feed or a town")
    }

    func testAMorningIsNamedByItsDay() {
        func day(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: .now)! }
        func title(_ n: Int) -> String { Aim(date: day(n), name: "Sunrise").title }
        XCTAssertTrue(title(0).hasPrefix("Sunrise today at "), title(0))
        XCTAssertTrue(title(1).hasPrefix("Sunrise tomorrow at "), title(1))
        XCTAssertTrue(title(3).hasPrefix("Sunrise \(day(3).formatted(.dateTime.weekday(.wide))) at "), title(3))
        // Ten days hold two of the same weekday: the date is said too.
        XCTAssertTrue(title(8).hasPrefix("Sunrise \(day(8).formatted(.dateTime.weekday(.wide).month(.abbreviated).day())) at "), title(8))
    }

    func testAboveTheCloudsLeadsWithTheHighestSummit() {
        func gem(_ id: String, _ kind: Kind, _ ele: Double?, _ km: Double = 10) -> Gem { Gem(candidate: Candidate(id: id, name: id, kind: kind, metres: km * 1_000, latitude: 0, longitude: 0, ele: ele)) }
        let cards = [gem("bar", .view, nil), gem("hill", .peak, 280), gem("beach", .beach, 2), gem("alp", .peak, 4_350, 60), gem("far", .peak, 1_300, 90), gem("mountain", .peak, 784), gem("bump", .peak, nil)]
        XCTAssertEqual(Taste.lead(.init(cards: cards, rows: []), liked: [.clouds]).cards.map(\.id), ["mountain", "hill", "bump", "alp", "far", "bar", "beach"])
        XCTAssertTrue(Feed.indoors("Top of the Mark")); XCTAssertFalse(Feed.indoors("Top of the World"))
    }

    /// Connected there is nothing left to do, and iOS is asked only where it was never asked.
    func testWhatIsNotConnectedSaysWhatToDo() {
        XCTAssertNil(Plug.health(nil).state); XCTAssertNil(Plug.health(nil).next)
        XCTAssertEqual(Plug.health(.notAsked).next, .connect); XCTAssertFalse(Plug.health(.notAsked).on)
        XCTAssertEqual(Plug.health(.asked(saves: false)).next, .health); XCTAssertFalse(Plug.health(.asked(saves: false)).on)
        XCTAssertTrue(Plug.health(.asked(saves: true)).on); XCTAssertNil(Plug.health(.asked(saves: true)).next)
        XCTAssertNil(Plug.health(.unavailable).next)
        XCTAssertEqual(Plug.watch(.missing).next, .watch)
        for s in [WatchLink.State.ready, .joined] { XCTAssertTrue(Plug.watch(s).on); XCTAssertNil(Plug.watch(s).next) }
        for s in [WatchLink.State.none, .lost] { XCTAssertFalse(Plug.watch(s).on); XCTAssertNil(Plug.watch(s).next) }
    }

    /// Connecting comes after everything else, the prices included.
    func testConnectIsTheLastStep() {
        XCTAssertNil(FirstRun.Step(rawValue: FirstRun.Step.connect.rawValue + 1))
        XCTAssertGreaterThan(FirstRun.Step.connect.rawValue, FirstRun.Step.offer.rawValue)
    }

    func testLikedKindsLeadAndNothingIsLost() {
        func gem(_ id: String, _ k: Kind, photo: String? = "x.jpg") -> Gem {
            var c = Candidate(id: id, name: id, kind: k, metres: 1_000, latitude: 37, longitude: -122); c.photoFile = photo
            return Gem(candidate: c)
        }
        let found = Feed.Found(cards: [gem("a", .cafe), gem("b", .peak), gem("c", .beach), gem("d", .view)], rows: [gem("e", .waterfall), gem("f", .park, photo: nil)])
        XCTAssertEqual(Taste.lead(found, liked: []), found)
        let high = Taste.lead(found, liked: [.clouds])
        XCTAssertEqual(high.cards.map(\.id), ["b", "d", "a", "c"]); XCTAssertEqual(high.rows, found.rows)
        // None among the cards: the liked row with a photo leads.
        let wet = Taste.lead(found, liked: [.water])
        XCTAssertEqual(wet.cards.map(\.id), ["e", "a", "b", "c", "d"]); XCTAssertEqual(wet.rows.map(\.id), ["f"])
        // A liked row without a photo stays where it is.
        XCTAssertEqual(Taste.lead(found, liked: [.trails]).cards, found.cards)
    }

    /// The first screen's mountain is in the app: its land is drawn with no network.
    func testTheFirstMountainNeedsNoNetwork() async {
        for (z, xs, ys) in [(10, 182...183, 342...344), (12, 731...733, 1372...1374)] {
            for x in xs { for y in ys { XCTAssertNotNil(Bundle.main.url(forResource: "\(z)-\(x)-\(y)", withExtension: "tile"), "\(z) \(x) \(y)") } }
        }
        let m = Mountain(Mountain.first); await m.load()
        XCTAssertNotNil(m.land?.ground.fine); XCTAssertGreaterThan(m.rise, 400)
    }

    /// About a minute of windows and live sky; run alone with TEST_RUNNER_SIZES=1 (in the full suite it made the
    /// StoreKit tests' test App Store time out).
    func testDrawnOnSmallestAndLargestPhone() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIZES"] == "1", "set TEST_RUNNER_SIZES=1")
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { throw XCTSkip("no scene") }
        let finder = Finder()
        finder.feed = [Gem(candidate: Candidate(id: "t1", name: "East Peak", kind: .peak, metres: 22_000, latitude: 37.9293, longitude: -122.5776),
                           shot: SkyPhotos.sunset)]
        _ = try await EngineTests.shop()
        let store = Store(); await store.load(); XCTAssertEqual(store.offers.count, 3)
        try FileManager.default.createDirectory(atPath: "/tmp/fr/sizes", withIntermediateDirectories: true)
        // iPhone SE (3rd generation) and iPhone 17 Pro Max, in points. The safe areas are this simulator's (47 top,
        // 34 bottom), not those phones' own.
        let phones: [(String, CGSize)] = [("se", CGSize(width: 375, height: 667)), ("promax", CGSize(width: 440, height: 956))]
        for (phone, size) in phones {
            // The largest iPhone at the largest text is what the UI tests look at.
            for (text, type) in phone == "se" ? [("normal", DynamicTypeSize.large), ("largest", .accessibility5)] : [("normal", .large)] {
                for step in [FirstRun.Step.promise, .taste, .town, .place, .offer, .connect] {
                    let view = FirstRun(finder: finder, start: step) {}.dynamicTypeSize(type).environment(SkyAlerts()).environment(store).environment(Social())
                    let host = UIHostingController(rootView: view)
                    let window = UIWindow(windowScene: scene)
                    window.frame = CGRect(origin: .zero, size: size)
                    window.rootViewController = host
                    window.isHidden = false
                    // Their place has to be found first.
                    try await Task.sleep(for: .seconds(step.rawValue >= FirstRun.Step.place.rawValue ? 15 : step == .promise ? 6 : 3))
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
