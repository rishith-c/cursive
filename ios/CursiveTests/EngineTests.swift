import os
import StoreKit
import StoreKitTest
import XCTest
@testable import Cursive

final class EngineTests: XCTestCase {
    func place(_ name: String, _ kind: Kind = .park, metres: Double = 1_000, lat: Double = 37.77, lon: Double = -122.45, look: Bool = false, id: String? = nil) -> Candidate {
        Candidate(id: id ?? name + "\(lat)\(lon)", name: name, kind: kind, metres: metres, latitude: lat, longitude: lon, lookAround: look)
    }

    func testScoringPrefersViewsLookAroundAndNearness() {
        XCTAssertGreaterThan(Hidden.score(place("A", .view), radius: 5_000), Hidden.score(place("B", .cafe), radius: 5_000))
        XCTAssertGreaterThan(Hidden.score(place("A", .park, look: true), radius: 5_000), Hidden.score(place("A", .park), radius: 5_000))
        XCTAssertGreaterThan(Hidden.score(place("A", metres: 500), radius: 5_000), Hidden.score(place("A", metres: 4_500), radius: 5_000))
        XCTAssertTrue(Hidden.rank([place("Far", metres: 9_000)], radius: 5_000, count: 5).isEmpty)
    }

    /// Mario's find: one bad connection wrote "no photo" to the phone and hid a place's photo for 14 days.
    func testAMissingPhotoIsNotRemembered() throws {
        let file = URL.temporaryDirectory.appending(path: "kept-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        try JSONEncoder().encode(Shot?.none).write(to: file)
        XCTAssertNil(GemFinder.kept(file), "a kept 'none' must be looked for again")
        let shot = Shot(file: "a.jpg", source: .commons, credit: nil, page: nil, colours: [], quality: 1)
        try JSONEncoder().encode(shot).write(to: file)
        XCTAssertEqual(GemFinder.kept(file)?.file, "a.jpg")
        try FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(-15 * 86_400)], ofItemAtPath: file.path())
        // A fresh URL: one that was read before remembers its old date.
        XCTAssertNil(GemFinder.kept(URL(filePath: file.path())), "older than 14 days")
    }

    /// A failed photo is asked for again, and a refusal does not leave photos blurred until the next day.
    func testAPhotoIsAskedForAgain() {
        var g = Photos.Gate(); let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertTrue(g.ask("a", at: now)); XCTAssertTrue(g.ask("a", at: now)); XCTAssertTrue(g.ask("a", at: now))
        XCTAssertFalse(g.ask("a", at: now), "gentle: three tries")
        XCTAssertTrue(g.ask("b", at: now)); g.refused("b", after: 120, at: now)
        XCTAssertFalse(g.ask("b", at: now + 119)); XCTAssertTrue(g.ask("b", at: now + 121))
        g.refused("b", after: nil, at: now + 121)
        XCTAssertFalse(g.ask("c", at: now + 700)); XCTAssertTrue(g.ask("c", at: now + 722), "ten minutes when Commons names no time")
    }

    /// Ten photos measured at once all come back: Vision held every shared thread, and none did (iPhone 17 Pro, 2026-12-25).
    func testManyPhotosMeasuredAtOnce() async throws {
        let ctx = CGContext(data: nil, width: 960, height: 640, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.setFillColor(CGColor(red: 1, green: 0.3, blue: 0, alpha: 1)); ctx.fill(CGRect(x: 380, y: 220, width: 200, height: 200))
        let cg = try XCTUnwrap(ctx.makeImage()), start = Date.now
        let n = await withTaskGroup(of: Void.self) { g in
            for _ in 0..<24 { g.addTask { _ = await Photos.focus(cg) } }
            var n = 0; for await _ in g { n += 1 }; return n
        }
        XCTAssertEqual(n, 24); XCTAssertLessThan(Date.now.timeIntervalSince(start), 6, "two seconds is the most any photo waits")
    }

    /// Commons allows two downloads at a time, and what is on screen goes first.
    func testTwoAtATimeAndTheScreenFirst() async {
        let line = Photos.Line(), order = OSAllocatedUnfairLock(initialState: [String]())
        await line.enter(ahead: false); await line.enter(ahead: false)
        let below = Task { await line.enter(ahead: false); order.withLock { $0.append("below") }; await line.leave() }
        try? await Task.sleep(for: .milliseconds(100))
        let screen = Task { await line.enter(ahead: true); order.withLock { $0.append("screen") }; await line.leave() }
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(order.withLock { $0 }, [], "a third waits")
        await line.leave(); await below.value; await screen.value
        XCTAssertEqual(order.withLock { $0 }, ["screen", "below"])
    }

    /// The widest copy on the phone is the one drawn, whichever screen fetched it.
    func testTheWidestCopyIsShown() throws {
        let dir = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        var s = Shot(file: "db-12ab-330.jpg", source: .commons, credit: nil, page: nil, colours: [], quality: 1); s.width = 330
        XCTAssertEqual(Photos.widest(s, in: dir).file, "db-12ab-330.jpg")
        try Data([1]).write(to: dir.appending(path: "db-12ab-1280.jpg"))
        XCTAssertEqual(Photos.widest(s, in: dir).file, "db-12ab-1280.jpg")
        s.file = "db-12ab-small.jpg"; s.tiny = s.file; s.width = nil
        XCTAssertTrue(s.waiting); XCTAssertFalse(Photos.widest(s, in: dir).waiting)
        XCTAssertEqual(Photos.base("sky-fog.jpg"), "sky-fog.jpg")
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
        XCTAssertTrue(FreeTier.canPlan(pro: false, plansThisWeek: 0))
        XCTAssertFalse(FreeTier.canPlan(pro: false, plansThisWeek: 1))
        XCTAssertTrue(FreeTier.canPlan(pro: true, plansThisWeek: 9))
        let calendar = Calendar(identifier: .gregorian)
        let night = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(FreeTier.week(night, calendar: calendar), FreeTier.week(night + 60, calendar: calendar))
    }

    /// Facts, not a sentence repeating the title, and a distance that cannot be read as a height.
    func testLinesAreFactsAndDistancesAreNotFeet() {
        var peak = place("East Peak", .peak, metres: 20_921); peak.ele = 784
        XCTAssertEqual(Line.facts(Gem(candidate: peak, area: "Mill Valley")), "Peak · 13 mi · 2,572 ft high")
        XCTAssertEqual(Line.facts(Gem(candidate: place("Immigrant Point Overlook", .view, metres: 2_414), area: "San Francisco")), "Viewpoint · 1.5 mi")
        XCTAssertEqual(Gem.distance(442), "0.3 mi")
        XCTAssertEqual(Gem.distance(20), "0.1 mi")
        XCTAssertEqual(Gem.distance(16_000), "9.9 mi")
        XCTAssertEqual(Gem.distance(80_000), "50 mi")
    }

    /// An App Store that never answers, not even to being cancelled: the wait ends all the same, so Pro can say "Try again".
    func testAStoreThatHangsIsNotWaitedFor() async {
        let start = Date.now
        let answer = await Store.answer(within: 0.2) { () -> Int? in
            await withCheckedContinuation { c in DispatchQueue.global().asyncAfter(deadline: .now() + 20) { c.resume(returning: 1) } }
        }
        XCTAssertNil(answer); XCTAssertLessThan(Date.now.timeIntervalSince(start), 10)
        let quick = await Store.answer(within: 60) { 7 }
        XCTAssertEqual(quick, 7)
    }

    /// The year is paid for on the day it is bought: nothing is free first, here or in the test App Store.
    @MainActor func testYearlyIsPaidToday() async throws {
        let session = try await Self.shop()
        let store = Store()
        await store.load()
        XCTAssertNil(store.problem)
        XCTAssertEqual(store.products.map(\.id), [Store.monthly, Store.yearly, Store.lifetime])
        XCTAssertEqual(store.offers.map(\.shown), ["$9.99", "$49.99", "$80"])
        XCTAssertTrue(store.products.allSatisfy { $0.subscription?.introductoryOffer == nil }, "a plan starts free")
        XCTAssertFalse(store.pro)
        await store.buy(try XCTUnwrap(store.offers[.yearly]))
        XCTAssertTrue(store.pro); XCTAssertEqual(store.plan, .yearly); XCTAssertTrue(PayGate.paid, "the next start would wait at the gate")
        XCTAssertEqual(session.allTransactions().map(\.productIdentifier), [Store.yearly])
        var paid: [Transaction] = []
        for await e in Transaction.currentEntitlements { if case .verified(let v) = e { paid.append(v) } }
        XCTAssertEqual(paid.map(\.price), [Decimal(string: "49.99")]); XCTAssertNil(paid.first?.offer)
    }

    /// Paid once: Cursive is on for good, until the money is given back.
    @MainActor func testLifetimeIsBoughtOnce() async throws {
        let session = try await Self.shop()
        let store = Store(); await store.load()
        await store.buy(try XCTUnwrap(store.offers[.lifetime]))
        XCTAssertTrue(store.pro); XCTAssertEqual(store.plan, .lifetime); XCTAssertFalse(store.payingTwice); XCTAssertNil(store.problem)
        XCTAssertEqual(session.allTransactions().map(\.productIdentifier), [Store.lifetime])
        // Given back, it is off again, and nobody has to ask: the App Store tells. The app around the tests hears it too, and
        // writes down what it reads.
        try session.refundTransaction(identifier: XCTUnwrap(session.allTransactions().first).identifier)
        for _ in 0..<80 where store.pro || PayGate.paid { try await Task.sleep(for: .milliseconds(250)) }
        XCTAssertFalse(store.pro, "given back, and still in"); XCTAssertNil(store.plan); XCTAssertFalse(PayGate.paid, "given back, and in again at the next start")
    }

    /// Lifetime bought over a subscription that still renews: the page says so until that one is stopped.
    @MainActor func testLifetimeOverASubscriptionThatRenews() async throws {
        let session = try await Self.shop()
        let store = Store(); await store.load()
        await store.buy(try XCTUnwrap(store.offers[.monthly])); XCTAssertEqual(store.plan, .monthly); XCTAssertFalse(store.payingTwice)
        await store.buy(try XCTUnwrap(store.offers[.lifetime]))
        XCTAssertEqual(store.plan, .lifetime); XCTAssertTrue(store.payingTwice, "nobody is told they would pay twice")
        try session.disableAutoRenewForTransaction(identifier: XCTUnwrap(session.allTransactions().first { $0.productIdentifier == Store.monthly }).identifier)
        for _ in 0..<40 where store.payingTwice { try await Task.sleep(for: .milliseconds(250)); await store.refresh() }
        XCTAssertFalse(store.payingTwice, "still told so after stopping it"); XCTAssertEqual(store.plan, .lifetime)
    }

    /// The paywall opened while the App Store cannot be reached, then "Try again": the second load brings the prices and
    /// takes the problem line away, in the same store.
    @MainActor func testPricesCanBeLoadedAgainAfterAFailure() async throws {
        let session = try await Self.shop()
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .loadProducts)
        let store = Store()
        await store.load()
        XCTAssertTrue(store.products.isEmpty, "the failure was not simulated")
        XCTAssertNotNil(store.problem)
        XCTAssertFalse(store.busy, "Try again stays off")
        try await session.setSimulatedError(nil, forAPI: .loadProducts)
        await store.load()
        XCTAssertEqual(store.products.map(\.id), [Store.monthly, Store.yearly, Store.lifetime])
        XCTAssertNil(store.problem)
    }

    /// The simulator's test App Store, once it answers for all three products: on a simulator's first launch it starts late.
    /// Asks StoreKit itself, so a store that never starts is not read as a fault in the app's own loading.
    @MainActor static func shop() async throws -> SKTestSession {
        let session = try SKTestSession(configurationFileNamed: "Cursive")
        session.resetToDefaultState(); session.clearTransactions(); session.disableDialogs = true
        try await session.setSimulatedError(nil, forAPI: .loadProducts)
        let start = Date.now
        while (try? await Product.products(for: Offer.Plan.allCases.map(\.id)))?.count != 3 {
            guard Date.now.timeIntervalSince(start) < 120 else { throw NSError(domain: "The simulator's test App Store never started", code: 0) }
            try await Task.sleep(for: .milliseconds(250))
        }
        // Nobody has paid yet, and a new Store begins with what was known last time. Last of all: the app around the tests
        // reads the purchases as well, and could still write down those of the test before.
        PayGate.paid = false
        return session
    }

    func testNoAnswerDoesNotCountAsATry() {
    var g = Photos.Gate(); let now = Date(timeIntervalSince1970: 1_000_000)
    for _ in 0..<5 { XCTAssertTrue(g.ask("a", at: now), "no signal: asked again later"); g.unheard("a") }
    for _ in 0..<3 { XCTAssertTrue(g.ask("a", at: now)) }
    XCTAssertFalse(g.ask("a", at: now))
    }
}
