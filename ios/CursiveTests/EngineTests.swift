import StoreKit
import StoreKitTest
import XCTest
@testable import Cursive

final class EngineTests: XCTestCase {
    func place(_ name: String, _ kind: Kind = .park, metres: Double = 1_000, lat: Double = 37.77, lon: Double = -122.45, look: Bool = false, id: String? = nil) -> Candidate {
        Candidate(id: id ?? name + "\(lat)\(lon)", name: name, kind: kind, metres: metres, latitude: lat, longitude: lon, lookAround: look)
    }

    func testChainsAreLeftOut() {
        for chain in ["Starbucks", "STARBUCKS RESERVE", "Peet's Coffee & Tea", "Chick-fil-A", "P.F. Chang's", "7-Eleven", "Goodwill", "Target", "Café Dunkin’"] {
            XCTAssertEqual(Hidden.isChain(chain), chain != "Café Dunkin’", chain)
        }
        for small in ["Target Range Park", "Subway Terrace Overlook", "Columbia Park", "Andytown Coffee Roasters", "Tartine Bakery", "Starbucked Hill"] {
            XCTAssertFalse(Hidden.isChain(small), small)
        }
        let ranked = Hidden.rank([place("Starbucks", .cafe), place("Andytown Coffee Roasters", .cafe)], radius: 5_000, count: 5)
        XCTAssertEqual(ranked.map(\.name), ["Andytown Coffee Roasters"])
    }

    func testScoringPrefersViewsLookAroundAndNearness() {
        XCTAssertGreaterThan(Hidden.score(place("A", .view), radius: 5_000), Hidden.score(place("B", .cafe), radius: 5_000))
        XCTAssertGreaterThan(Hidden.score(place("A", .park, look: true), radius: 5_000), Hidden.score(place("A", .park), radius: 5_000))
        XCTAssertGreaterThan(Hidden.score(place("A", metres: 500), radius: 5_000), Hidden.score(place("A", metres: 4_500), radius: 5_000))
        XCTAssertTrue(Hidden.rank([place("Far", metres: 9_000)], radius: 5_000, count: 5).isEmpty)
    }

    /// The feed fills one place at a time: the same place, or the same photo, must not come in twice.
    @MainActor func testFeedDoesNotRepeatAPlaceOrItsPhoto() {
        func shot(_ page: String?) -> Shot { Shot(file: "a.jpg", source: .commons, credit: nil, page: page.flatMap(URL.init(string:)), colours: [], quality: 1) }
        let hill = place("Corona Heights", .peak, id: "maps"), shown = Gem(candidate: hill, area: nil, shot: shot("https://example.org/1"))
        XCTAssertTrue(GemFinder.repeats(shown, place("Corona Heights", .peak, id: "osm"), shot("https://example.org/2")), "same place from the other map")
        XCTAssertTrue(GemFinder.repeats(shown, place("Tank Hill", .peak, lat: 37.76), shot("https://example.org/1")), "same photo")
        XCTAssertFalse(GemFinder.repeats(shown, place("Tank Hill", .peak, lat: 37.76), shot("https://example.org/3")))
        XCTAssertFalse(GemFinder.repeats(Gem(candidate: hill, area: nil, shot: shot(nil)), place("Tank Hill", .peak, lat: 37.76), shot(nil)), "no page is not a shared photo")
    }

    func testVarietyBeatsFivePlacesOfOneKind() {
        let parks = (1...5).map { place("Park \($0)", .park, metres: Double($0) * 100, lat: 37 + Double($0) / 100) }
        let ranked = Hidden.rank(parks + [place("Bakery", .bakery, metres: 3_000), place("Beach", .beach, metres: 4_000)], radius: 5_000, count: 4)
        XCTAssertEqual(Set(ranked.map(\.kind)), [.park, .bakery, .beach])
    }

    func testDuplicatesAreMerged() {
        let a = place("Twin Peaks", .view, lat: 37.7544, lon: -122.4477, id: "1")
        let sameNameNear = place("Twin  Peaks!", .view, lat: 37.7550, lon: -122.4480, id: "2")
        let sameNameFar = place("Twin Peaks", .view, lat: 37.80, lon: -122.40, id: "3")
        let beachA = place("Ocean Beach", .beach, lat: 37.7594, lon: -122.5107, id: "b1"), beachB = place("Ocean Beach", .beach, lat: 37.7500, lon: -122.5100, id: "b2")
        XCTAssertEqual(Hidden.unique([beachA, beachB]).count, 1, "one long beach, two map entries")
        let sameId = place("Twin Peaks Summit", .park, id: "1")
        XCTAssertEqual(Hidden.unique([a, sameNameNear, sameNameFar, sameId]).map(\.id).sorted(), ["1", "3"])
    }

    func testFreeTier() {
        XCTAssertTrue(FreeTier.canOpen("a", pro: false, openedToday: []))
        XCTAssertTrue(FreeTier.canOpen("c", pro: false, openedToday: ["a", "b"]))
        XCTAssertFalse(FreeTier.canOpen("d", pro: false, openedToday: ["a", "b", "c"]))
        XCTAssertTrue(FreeTier.canOpen("b", pro: false, openedToday: ["a", "b", "c"]), "opening one again does not count twice")
        XCTAssertTrue(FreeTier.canOpen("z", pro: true, openedToday: ["a", "b", "c", "d"]))
        XCTAssertTrue(FreeTier.canPlan(pro: false, plansThisWeek: 0))
        XCTAssertFalse(FreeTier.canPlan(pro: false, plansThisWeek: 1))
        XCTAssertTrue(FreeTier.canPlan(pro: true, plansThisWeek: 9))
        XCTAssertNil(FreeTier.people(pro: false), "free plans take any number of guests")
        XCTAssertNil(FreeTier.people(pro: true))
        let calendar = Calendar(identifier: .gregorian)
        let night = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNotEqual(FreeTier.day(night, calendar: calendar), FreeTier.day(night + 86_400, calendar: calendar))
        XCTAssertEqual(FreeTier.week(night, calendar: calendar), FreeTier.week(night + 60, calendar: calendar))
    }

    func testLinesAddNoFacts() {
        let gem = Gem(candidate: place("Andytown", .cafe, metres: 1_200), area: "San Francisco")
        XCTAssertTrue(Line.honest("A café just 0.7 mi away in San Francisco, worth the trip.", gem: gem) || gem.distance != "0.7 mi")
        XCTAssertTrue(Line.honest("Come visit Andytown, a café in San Francisco.", gem: gem))
        XCTAssertFalse(Line.honest("A quiet café near you in San Francisco.", gem: gem), "quiet is not a fact")
        XCTAssertFalse(Line.honest("Come visit Andytown for a peaceful walk along the shore.", gem: gem))
        XCTAssertFalse(Line.honest("Rated 4.8 stars by locals.", gem: gem))
        XCTAssertFalse(Line.honest("Open until 9, with the best pastries in town.", gem: gem))
        XCTAssertTrue(Line.template(gem).hasPrefix("A café "))
        XCTAssertTrue(Line.honest(Line.template(gem), gem: gem), Line.template(gem))
    }

    @MainActor func testSevenDayTrialPurchase() async throws {
        let session = try SKTestSession(configurationFileNamed: "Cursive")
        session.resetToDefaultState(); session.clearTransactions(); session.disableDialogs = true
        let store = Store()
        await store.load()
        // The test StoreKit session can take a moment to serve products after it is made.
        for _ in 0..<6 where store.products.isEmpty { try await Task.sleep(for: .milliseconds(500)); await store.load() }
        XCTAssertNil(store.problem)
        XCTAssertEqual(store.products.map(\.id), [Store.yearly, Store.monthly])
        let yearly = try XCTUnwrap(store.products.first)
        XCTAssertEqual(yearly.trial, "7 days")
        XCTAssertTrue(store.trialAvailable)
        XCTAssertFalse(store.pro)
        await store.buy(yearly)
        XCTAssertTrue(store.pro)
        XCTAssertFalse(store.trialAvailable)
        let t = try XCTUnwrap(session.allTransactions().first)
        XCTAssertEqual(t.productIdentifier, Store.yearly)
        var offer: Transaction.Offer?
        for await e in Transaction.currentEntitlements { if case .verified(let v) = e { offer = v.offer } }
        XCTAssertEqual(offer?.type, .introductory)
        XCTAssertEqual(offer?.paymentMode, .freeTrial)
    }
}
