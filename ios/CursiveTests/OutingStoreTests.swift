import SwiftData
import XCTest
@testable import Cursive

/// Every coordinate here is invented: a made-up hill in the middle of the Pacific, and offsets from it.
enum Fake {
    static let start = Date(timeIntervalSince1970: 1_800_000_000)
    static let top = Point(lat: 10, lon: -150)
    /// A plan to the top, with a straight walk of `walk` metres from the south.
    static func plan(_ id: String = "fake-hill", name: String = "Fake Hill", walk: Double = 1000) -> Plan {
        var p = Plan(placeID: id, placeName: name, kind: .peak, lat: top.lat, lon: top.lon, moment: start + 3600, momentName: "Sunrise")
        p.walkMetres = walk
        p.walk = stride(from: -walk, through: 0, by: 50).map { let q = top.moved(east: 0, north: $0); return [q.lat, q.lon] }
        return p
    }
    /// An outing with one sample every 10 s at an even pace, up to the top when `reach`, else 5 km away.
    static func run(start: Date = start, metres: Double = 2000, seconds: Double = 1500, rest: Double = 0, climb: Double? = 80, kind: OutingKind = .hike, reach: Bool = true) -> Run {
        let n = max(1, Int(seconds / 10))
        return Run(start: start, mode: kind.rawValue, name: "Fake Hill", samples: (0...n).map { i in
            let k = Double(i) / Double(n)
            return Sample(t: k * seconds, d: k * metres, climb: climb.map { $0 * k }, height: 100 + 80 * k, heart: 120,
                          point: top.moved(east: 0, north: (reach ? 0 : -5000) - metres * (1 - k)), at: k * (seconds + rest))
        })
    }
    static func folder() -> URL {
        let u = URL.temporaryDirectory.appending(path: "cursive-tests-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
}

/// The audit's first finding: an outing was recorded in memory and forgotten at Finish.
@MainActor final class OutingStoreTests: XCTestCase {
    private func outings() throws -> Outings { Outings(ModelContext(try .cursive(at: Fake.folder().appending(path: "cursive.store")))) }

    func testAFinishedOutingIsThereAfterARelaunch() throws {
        let url = Fake.folder().appending(path: "cursive.store"), run = Fake.run(rest: 300)
        try autoreleasepool { _ = try Outings(ModelContext(.cursive(at: url))).save(run, plan: Fake.plan()) }
        // A new container on the same file is what the next launch opens.
        let o = try XCTUnwrap(Outings(ModelContext(.cursive(at: url))).one(run.id))
        XCTAssertEqual(o.placeName, "Fake Hill"); XCTAssertEqual(o.placeID, "fake-hill"); XCTAssertEqual(o.kind, .hike)
        XCTAssertEqual(o.start, run.start); XCTAssertEqual(o.end, run.start + 1800)
        XCTAssertEqual(o.elapsed, 1800); XCTAssertEqual(o.moving, 1500)
        XCTAssertEqual(o.metres, 2000); XCTAssertEqual(o.climb, 80); XCTAssertEqual(o.heart, 120); XCTAssertTrue(o.reached)
        let back = try XCTUnwrap(o.run)
        XCTAssertEqual(back.samples, run.samples, "the route, heights and heart rate came back changed")
        XCTAssertEqual(back.route.count, run.samples.count)
        XCTAssertEqual(back.splits(1000).map(\.seconds), [750, 750])
        XCTAssertEqual(o.plan?.walk, Fake.plan().walk)
    }

    func testTheSameOutingIsKeptOnce() throws {
        let s = try outings(), run = Fake.run()
        try s.save(run, plan: Fake.plan()); try s.save(run, plan: Fake.plan())
        XCTAssertEqual(s.all().count, 1)
        XCTAssertEqual(s.context.existing(Fake.plan().gem)?.visits.count, 1)
    }

    /// The list must not pay for the recordings: after listing, no track has been read.
    func testTheListLeavesTheRecordingsOnDisk() throws {
        let url = Fake.folder().appending(path: "cursive.store")
        try autoreleasepool { let s = Outings(ModelContext(try .cursive(at: url))); for i in 0..<3 { try s.save(Fake.run(start: Fake.start + Double(i) * 86_400), plan: Fake.plan()) } }
        let s = Outings(ModelContext(try .cursive(at: url)))
        XCTAssertEqual(s.all().map(\.metres), [2000, 2000, 2000])
        let tracks = try s.context.fetchIdentifiers(FetchDescriptor<OutingTrack>())
        XCTAssertEqual(tracks.count, 3)
        for t in tracks { XCTAssertNil(s.context.registeredModel(for: t) as OutingTrack?, "listing read a recording") }
        // The series is not a column of the outing. Its bests are: a hundred bytes.
        XCTAssertFalse(Schema([Outing.self]).entitiesByName["Outing"]!.attributes.contains { $0.valueType == Data.self && !["shotData", "bestsData"].contains($0.name) })
        XCTAssertTrue(s.all().allSatisfy { ($0.bestsData?.count ?? 0) < 200 && $0.effort.bests != nil }); for t in tracks { XCTAssertNil(s.context.registeredModel(for: t) as OutingTrack?) }
    }

    func testNewestFirstAndByPlace() throws {
        let s = try outings()
        for (i, id) in ["a", "b", "a"].enumerated() { try s.save(Fake.run(start: Fake.start + Double(i) * 86_400), plan: Fake.plan(id)) }
        XCTAssertEqual(s.all().map(\.placeID), ["a", "b", "a"])
        XCTAssertEqual(s.all().map(\.start), [2, 1, 0].map { Fake.start + $0 * 86_400 })
        XCTAssertEqual(s.at(place: "a").count, 2)
        XCTAssertEqual(s.at(place: "none").count, 0)
        XCTAssertNil(s.one(UUID()))
    }

    func testTotals() throws {
        var c = Calendar(identifier: .iso8601); c.timeZone = .gmt
        func day(_ y: Int, _ m: Int, _ d: Int) -> Date { c.date(from: DateComponents(year: y, month: m, day: d, hour: 9))! }
        let s = try outings()
        // Monday 2026-12-28 and Friday 2027-01-01 are one ISO week in two months and two years.
        try s.save(Fake.run(start: day(2026, 12, 28), metres: 3000), plan: Fake.plan())
        try s.save(Fake.run(start: day(2027, 1, 1), metres: 1000, reach: false), plan: Fake.plan())
        try s.save(Fake.run(start: day(2027, 1, 20), metres: 5000, kind: .run), plan: Fake.plan())
        XCTAssertEqual(s.totals(by: .weekOfYear, calendar: c).map(\.metres), [5000, 4000])
        XCTAssertEqual(s.totals(by: .month, calendar: c).map(\.metres), [6000, 3000])
        XCTAssertEqual(s.totals(by: .year, calendar: c).map(\.count), [2, 1])
        XCTAssertEqual(s.totals(by: .weekOfYear, calendar: c)[1].reached, 1)
        XCTAssertEqual(s.totals(by: .year, kind: .run, calendar: c).map(\.metres), [5000])
        XCTAssertEqual(s.totals(by: .month, calendar: c)[0].moving, 3000)
    }

    func testRecords() throws {
        let s = try outings()
        try s.save(Fake.run(start: Fake.start, metres: 9000, seconds: 9000, climb: 50), plan: Fake.plan("long"))
        try s.save(Fake.run(start: Fake.start + 1e5, metres: 2000, seconds: 1000, climb: 400), plan: Fake.plan("fast"))
        try s.save(Fake.run(start: Fake.start + 2e5, metres: 300, seconds: 60, climb: nil), plan: Fake.plan("sprint"))
        try s.save(Fake.run(start: Fake.start + 3e5, metres: 30_000, seconds: 5000, kind: .ride), plan: Fake.plan("ride"))
        let r = s.records(.hike)
        XCTAssertEqual(r.longest?.placeID, "long"); XCTAssertEqual(r.longestTime?.placeID, "long")
        XCTAssertEqual(r.highest?.placeID, "fast")
        XCTAssertEqual(r.fastest?.placeID, "fast", "300 m is too short for a pace record")
        XCTAssertNil(s.records(.run).longest)
    }

    func testDeleteTakesTheRecordingAndItsVisit() throws {
        let s = try outings(), a = Fake.run(), b = Fake.run(start: Fake.start + 86_400)
        try s.save(a, plan: Fake.plan()); try s.save(b, plan: Fake.plan())
        XCTAssertEqual(s.context.existing(Fake.plan().gem)?.lastVisit, b.start)
        try s.delete(b.id)
        XCTAssertEqual(s.all().map(\.id), [a.id])
        XCTAssertEqual(try s.context.fetchCount(FetchDescriptor<OutingTrack>()), 1, "the recording stayed behind")
        XCTAssertEqual(s.context.existing(Fake.plan().gem)?.visits, [a.start])
        XCTAssertEqual(s.context.existing(Fake.plan().gem)?.lastVisit, a.start)
    }

    func testOnlyAnOutingThatReachedThePlaceIsAVisit() throws {
        let s = try outings()
        try s.save(Fake.run(reach: false), plan: Fake.plan())
        XCTAssertEqual(s.all().count, 1); XCTAssertFalse(s.all()[0].reached)
        XCTAssertNil(s.context.existing(Fake.plan().gem))
    }

    /// Someone who has the app today: a store made with places only opens with the new model, and nothing is lost.
    func testSavedPlacesSurviveTheNewModel() throws {
        let url = Fake.folder().appending(path: "cursive.store"), day = Fake.start
        try autoreleasepool {
            // Exactly how the app opened its store before outings existed.
            let old = ModelContext(try ModelContainer(for: Place.self, configurations: ModelConfiguration(url: url)))
            for i in 0..<5 {
                let p = Place(Gem(candidate: Candidate(id: "p\(i)", name: "Place \(i)", kind: .peak, metres: 0, latitude: 10 + Double(i), longitude: -150, ele: 300)))
                p.saved = i != 4; p.savedAt = day + Double(i)
                if i > 2 { p.visit(day) }
                old.insert(p)
            }
            try old.save()
        }
        let s = Outings(ModelContext(try .cursive(at: url)))
        let places = try s.context.fetch(FetchDescriptor<Place>(sortBy: [SortDescriptor(\.id)]))
        XCTAssertEqual(places.map(\.name), (0..<5).map { "Place \($0)" })
        XCTAssertEqual(places.map(\.saved), [true, true, true, true, false])
        XCTAssertEqual(places.map(\.savedAt), (0..<5).map { day + Double($0) })
        XCTAssertEqual(places.map(\.visits), [[], [], [], [day], [day]])
        XCTAssertEqual(places[0].ele, 300)
        try s.save(Fake.run(), plan: Fake.plan())
        XCTAssertEqual(s.all().count, 1, "the migrated store does not take outings")
    }

    // into a test class of CursiveTests/OutingStoreTests.swift
    /// Run on Tuesday morning in Tokyo, looked at from anywhere: it stays Tuesday morning.
    @MainActor func testAnOutingKeepsTheClockOfWhereItWasMade() throws {
        let tokyo = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo")), start = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-05-12T07:00:00+09:00"))
        let o = try Outing(Run(start: start, name: "", samples: [Sample(t: 0, d: 0), Sample(t: 600, d: 1000)]), plan: nil, reached: false)
        o.zone = "Asia/Tokyo"
        XCTAssertEqual(o.local, tokyo); XCTAssertEqual(o.run?.local, tokyo)
        XCTAssertEqual(Say.day(o.start, weekday: false, zone: o.local), Say.day(start + 3600, weekday: false, zone: tokyo))
        o.zone = nil
        XCTAssertEqual(o.local, .current); XCTAssertEqual(o.run?.local, .current)
    }

    /// Run on 1 January in Tokyo and on Kiritimati, looked at from Pago Pago where it was still December: History counts it in January, as This week and the badges do.
    func testATotalGoesByTheDateWhereItWasMade() throws {
        var c = Calendar(identifier: .gregorian); c.timeZone = try XCTUnwrap(TimeZone(identifier: "Pacific/Pago_Pago"))
        let december = try XCTUnwrap(c.date(from: DateComponents(year: 2026, month: 12, day: 10))), january = try XCTUnwrap(c.date(from: DateComponents(year: 2027, month: 1, day: 10)))
        for (time, zone) in [("2027-01-01T08:00:00+09:00", "Asia/Tokyo"), ("2027-01-01T00:30:00+14:00", "Pacific/Kiritimati")] {
            let s = try outings(), start = try XCTUnwrap(ISO8601DateFormatter().date(from: time))
            let o = try s.save(Fake.run(start: start), plan: Fake.plan())
            o.zone = zone
            XCTAssertEqual(s.total(.month, now: january, calendar: c).count, 1, zone); XCTAssertEqual(s.total(.month, now: december, calendar: c).count, 0, zone)
            XCTAssertEqual(s.total(.year, now: january, calendar: c).metres, 2000, zone)
        }
    }
}
