import SwiftData
import XCTest
@testable import Cursive

/// The outing as the app kept it before it had bests: what is on the phones of people who have Cursive today. The names are the
/// store's own, so these stand in a type of their own.
private enum Before {
    @Model final class Outing {
        @Attribute(.unique) var id: UUID
        var planID: UUID?
        var placeID: String
        var placeName: String
        var placeKind: String
        var latitude: Double
        var longitude: Double
        var kindName: String
        var start: Date
        var end: Date
        var zone: String?
        var moving: Double
        var metres: Double
        var climb: Double?
        var heart: Double?
        var reached: Bool
        var wantsHealth = false
        var inHealth = false
        var onWatch = false
        var energy: Double?
        var source = ""
        var shotData: Data?
        @Relationship(deleteRule: .cascade) var track: OutingTrack?

        init(_ run: Run, plan: Plan?) throws {
            id = run.id; placeID = plan?.placeID ?? ""; placeName = plan?.placeName ?? run.name; placeKind = plan?.kind.rawValue ?? ""
            latitude = plan?.lat ?? run.route.first?.lat ?? 0; longitude = plan?.lon ?? run.route.first?.lon ?? 0
            kindName = run.mode; start = run.start; end = run.start + run.elapsed
            moving = run.seconds; metres = run.metres; climb = run.climb; heart = run.heart; reached = plan != nil
            track = OutingTrack(run: try Packed.encode(run), plan: try plan.map { try Packed.encode($0) } ?? Packed.encode(Workout?.none))
        }
    }
    @Model final class OutingTrack {
        @Attribute(.externalStorage) var run: Data
        @Attribute(.externalStorage) var plan: Data
        init(run: Data, plan: Data) { self.run = run; self.plan = plan }
    }
}

/// The best stretches on disk: kept with a new outing, and found later for those from before.
@MainActor final class KeptBestsTests: XCTestCase {
    /// A run of 6 km at an even four metres a second, and a hike of an hour and a half up to the made-up hill.
    private let run = Fake.run(metres: 6000, seconds: 1500, climb: nil, kind: .run, reach: false)
    private let hike = Fake.run(start: Fake.start + 86_400, metres: 4000, seconds: 5400, climb: 420)

    private func old(_ some: [(Run, Plan?)], at url: URL) throws {
        try autoreleasepool {
            // Exactly the schema of the app before: its own names, without the new attribute.
            let schema = Schema([Place.self, Before.Outing.self, Before.OutingTrack.self]), box = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)), context = ModelContext(box)
            for (r, p) in some { context.insert(try Before.Outing(r, plan: p)) }
            try context.save()
        }
    }
    private func waiting(_ box: ModelContainer) throws -> Int { try ModelContext(box).fetch(FetchDescriptor<Outing>()).count { $0.bestsData == nil } }

    func testANewOutingHasThemAtOnce() throws {
        let s = Outings(ModelContext(try .cursive(at: Fake.folder().appending(path: "cursive.store"))))
        try s.save(run, plan: nil); try s.save(hike, plan: Fake.plan())
        let kept = try XCTUnwrap(s.one(run.id)?.effort.bests), climbed = try XCTUnwrap(s.one(hike.id)?.effort.bests)
        XCTAssertEqual(try XCTUnwrap(kept[.km5]).seconds, 1250, accuracy: 0.1); XCTAssertNil(kept.way, "from anywhere, to nowhere")
        XCTAssertEqual(try XCTUnwrap(climbed[.ft1000]).seconds, 304.8 / 420 * 5400, accuracy: 1); XCTAssertNotNil(climbed.way); XCTAssertNil(climbed[.km5])
    }
    /// Somebody updates the app: nothing is lost, their outings have no bests yet, and get them while the app is open.
    func testOutingsFromBefore() async throws {
        let url = Fake.folder().appending(path: "cursive.store"), bare = Run(start: Fake.start - 86_400, mode: "walk", name: "Morning walk", samples: [Sample(t: 0, d: 0, at: 0), Sample(t: 1800, d: 2000, at: 1800)])
        try old([(run, nil), (hike, Fake.plan()), (bare, nil)], at: url)
        let box = try ModelContainer.cursive(at: url), all = Outings(ModelContext(box)).all()
        XCTAssertEqual(all.map(\.id), [hike.id, run.id, bare.id]); XCTAssertEqual(all.map(\.metres), [4000, 6000, 2000]); XCTAssertEqual(all[0].placeName, "Fake Hill"); XCTAssertEqual(all[1].run?.samples, run.samples, "the recording came back changed")
        XCTAssertEqual(all.map(\.bestsData), [nil, nil, nil]); XCTAssertNil(all[1].effort.bests)

        await OldBests.find(box, rest: .milliseconds(10))
        let after = Outings(ModelContext(box))
        XCTAssertEqual(try waiting(box), 0)
        XCTAssertEqual(try XCTUnwrap(after.one(run.id)?.effort.bests?[.km5]).seconds, 1250, accuracy: 0.1); XCTAssertNotNil(after.one(hike.id)?.effort.bests?.way)
        XCTAssertEqual(after.one(bare.id)?.effort.bests, Bests(), "looked at, and nothing to find without its way")
        XCTAssertEqual(after.one(run.id)?.run?.samples, run.samples); XCTAssertEqual(after.one(hike.id)?.plan?.placeName, "Fake Hill")
    }
    /// Many at once, and one deleted meanwhile. Rules that have changed are looked at once more.
    func testAFewAtATime() async throws {
        let box = try ModelContainer.cursive(at: Fake.folder().appending(path: "cursive.store")), s = Outings(box.mainContext)
        for i in 0..<25 { try s.save(Fake.run(start: Fake.start + Double(i) * 86_400, metres: 3000, seconds: 900, climb: nil, kind: .run, reach: false), plan: nil) }
        for (i, o) in s.all().enumerated() { o.bestsData = i % 5 == 0 ? Data([Bests.version - 1, 1, 2]) : i % 5 == 1 ? o.bestsData : nil }
        try s.context.save()
        let first = try XCTUnwrap(s.all().last?.id), task = Task { await OldBests.find(box, rest: .milliseconds(40)) }
        try await Task.sleep(for: .milliseconds(15)); try s.delete(first)
        await task.value
        let now = try ModelContext(box).fetch(FetchDescriptor<Outing>())
        XCTAssertEqual(now.count, 24); XCTAssertTrue(now.allSatisfy { Bests.kept($0.bestsData) && $0.effort.bests?[.mile] != nil })
        // Nothing left to do: nothing is touched.
        await OldBests.find(box, rest: .zero); XCTAssertEqual(try waiting(box), 0)
    }
    /// A recording that cannot be read ends the search for it, not for the others.
    func testABrokenRecording() async throws {
        let box = try ModelContainer.cursive(at: Fake.folder().appending(path: "cursive.store")), s = Outings(ModelContext(box))
        try s.save(run, plan: nil); try s.save(hike, plan: Fake.plan())
        for o in s.all() { o.bestsData = nil }
        s.one(hike.id)?.track?.run = Data([1, 2, 3]); try s.context.save()
        await OldBests.find(box, rest: .zero)
        let after = Outings(ModelContext(box))
        XCTAssertEqual(after.one(hike.id)?.effort.bests, Bests()); XCTAssertNotNil(after.one(run.id)?.effort.bests?[.km5])
    }
    /// Closing the app in the middle loses only what was not kept yet.
    func testStopped() async throws {
        let box = try ModelContainer.cursive(at: Fake.folder().appending(path: "cursive.store")), s = Outings(ModelContext(box))
        for i in 0..<30 { try s.save(Fake.run(start: Fake.start + Double(i) * 86_400, metres: 2000, seconds: 700, climb: nil, kind: .run, reach: false), plan: nil).bestsData = nil }
        try s.context.save()
        let task = Task { await OldBests.find(box, rest: .milliseconds(100)) }
        try await Task.sleep(for: .milliseconds(160)); task.cancel(); await task.value
        let left = try waiting(box); XCTAssertGreaterThan(left, 0)
        let newest = Outings(ModelContext(box)).all().prefix(30 - left); XCTAssertTrue(newest.allSatisfy { $0.bestsData != nil }, "the newest first")
        await OldBests.find(box, rest: .zero); XCTAssertEqual(try waiting(box), 0)
    }
}
