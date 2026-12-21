import Foundation
import SwiftData

/// One finished outing, kept on this phone. Only the facts a list needs; the recording itself is in `OutingTrack`,
/// which SwiftData reads the first time `track` is touched, so a list of hundreds stays light.
@Model final class Outing {
    @Attribute(.unique) var id: UUID
    var planID: UUID?
    var placeID: String
    var placeName: String
    var placeKind: String
    var latitude: Double
    var longitude: Double
    /// `OutingKind`: hike, run or ride.
    var kindName: String
    var start: Date
    var end: Date
    /// Seconds spent moving: pauses are left out.
    var moving: Double
    var metres: Double
    var climb: Double?
    /// Average beats per minute while moving.
    var heart: Double?
    /// The recording came to the place, so it counts as a visit.
    var reached: Bool
    /// Writing to Health was allowed at Finish, and whether it is done. Wanted and not done is tried again at the next launch.
    var wantsHealth = false
    var inHealth = false
    var shotData: Data?
    @Relationship(deleteRule: .cascade) var track: OutingTrack?

    init(_ run: Run, plan: Plan, reached: Bool) throws {
        id = run.id; planID = plan.id
        placeID = plan.placeID; placeName = plan.placeName; placeKind = plan.kind.rawValue
        latitude = plan.lat; longitude = plan.lon
        kindName = run.mode; start = run.start; end = run.start + run.elapsed
        moving = run.seconds; metres = run.metres; climb = run.climb; heart = run.heart
        self.reached = reached
        shotData = try? JSONEncoder().encode(plan.shot)
        track = OutingTrack(run: try Packed.encode(run), plan: try Packed.encode(plan))
    }

    var kind: OutingKind { OutingKind(rawValue: kindName) ?? .hike }
    /// Seconds from Start to Finish, pauses included.
    var elapsed: Double { end.timeIntervalSince(start) }
    /// Seconds per metre while moving.
    var pace: Double? { metres >= 10 ? moving / metres : nil }
    var shot: Shot? { shotData.flatMap { try? JSONDecoder().decode(Shot.self, from: $0) } }

    /// The whole recording: `run.route`, `run.trace()` for heights, `run.splits(_:)`, heart rate. Reads the series from disk.
    var run: Run? { track.flatMap { try? Packed.decode(Run.self, from: $0.run) } }
    /// A GPX file of this outing to hand to a share sheet, named by place and day. Nil without a recorded way.
    func gpxFile() throws -> URL? { try run?.gpxFile(placeName) }
    /// The plan it was recorded for.
    var plan: Plan? { track.flatMap { try? Packed.decode(Plan.self, from: $0.plan) } }
}

/// The large part of an outing: every sample of the recording, and its plan. Packed, in files beside the database.
@Model final class OutingTrack {
    @Attribute(.externalStorage) var run: Data
    @Attribute(.externalStorage) var plan: Data
    init(run: Data, plan: Data) { self.run = run; self.plan = plan }
}

extension Run {
    func gpxFile(_ place: String) throws -> URL? {
        guard !route.isEmpty else { return nil }
        let day = start.formatted(.iso8601.year().month().day()), name = "\(place) \(day)".replacing(/[\/:\\]/, with: "-")
        let url = URL.temporaryDirectory.appending(path: name + ".gpx")
        try Data(gpx.utf8).write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}

/// JSON, compressed: about a tenth of the size for a recording.
enum Packed {
    static func encode(_ value: some Encodable) throws -> Data { try (JSONEncoder().encode(value) as NSData).compressed(using: .lzfse) as Data }
    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try JSONDecoder().decode(type, from: (data as NSData).decompressed(using: .lzfse) as Data)
    }
}

/// Everything the screens ask of the outings on this phone. Nothing here goes to a server.
@MainActor struct Outings {
    let context: ModelContext
    init(_ context: ModelContext) { self.context = context }

    /// Sums over one week, month or year.
    struct Total: Equatable, Sendable, Identifiable {
        var start: Date, count = 0, metres = 0.0, moving = 0.0, elapsed = 0.0, climb = 0.0, reached = 0
        var id: Date { start }
    }
    struct Records { var longest: Outing?, highest: Outing?, longestTime: Outing?, fastest: Outing? }

    /// For `@Query(Outings.newestFirst)` in a screen that should follow changes.
    nonisolated static var newestFirst: FetchDescriptor<Outing> { FetchDescriptor(sortBy: [SortDescriptor(\.start, order: .reverse)]) }

    /// Every outing, newest first.
    func all() -> [Outing] { (try? context.fetch(Self.newestFirst)) ?? [] }
    func one(_ id: UUID) -> Outing? { try? context.fetch(FetchDescriptor<Outing>(predicate: #Predicate { $0.id == id })).first }
    /// Outings still to be written to Health.
    var dueInHealth: [Outing] { (try? context.fetch(FetchDescriptor<Outing>(predicate: #Predicate { $0.wantsHealth && !$0.inHealth }))) ?? [] }
    /// The outings to one place, newest first.
    func at(place placeID: String) -> [Outing] {
        var d = Self.newestFirst
        d.predicate = #Predicate { $0.placeID == placeID }
        return (try? context.fetch(d)) ?? []
    }

    /// Totals for each `.weekOfYear`, `.month` or `.year` that has an outing, newest first.
    func totals(by period: Calendar.Component, kind: OutingKind? = nil, calendar: Calendar = .current) -> [Total] {
        var sums: [Date: Total] = [:]
        for o in all() where kind == nil || o.kind == kind {
            guard let start = calendar.dateInterval(of: period, for: o.start)?.start else { continue }
            var t = sums[start] ?? Total(start: start)
            t.count += 1; t.metres += o.metres; t.moving += o.moving; t.elapsed += o.elapsed; t.climb += o.climb ?? 0; t.reached += o.reached ? 1 : 0
            sums[start] = t
        }
        return sums.values.sorted { $0.start > $1.start }
    }

    /// The week, month or year that `now` is in; nothing in it is a count of 0.
    func total(_ period: Calendar.Component, now: Date, calendar: Calendar = .current) -> Total {
        let start = calendar.dateInterval(of: period, for: now)?.start ?? now
        return totals(by: period, calendar: calendar).first { $0.start == start } ?? Total(start: start)
    }

    /// The best of one kind of outing. The fastest counts from 1 km, so a short test is not a record.
    func records(_ kind: OutingKind) -> Records {
        let mine = all().filter { $0.kind == kind }
        func best(_ key: (Outing) -> Double?) -> Outing? { mine.filter { (key($0) ?? 0) > 0 }.max { key($0)! < key($1)! } }
        return Records(longest: best(\.metres), highest: best(\.climb), longestTime: best(\.moving),
                       fastest: best { o in o.metres >= 1000 ? o.pace.map { 1 / $0 } : nil })
    }

    /// Keeps a finished outing, and the visit when it reached its place. The same outing twice is kept once.
    @discardableResult func save(_ run: Run, plan: Plan) throws -> Outing {
        if let o = one(run.id) { return o }
        let o = try Outing(run, plan: plan, reached: run.reached(Point(lat: plan.lat, lon: plan.lon)))
        context.insert(o)
        if o.reached { context.place(for: plan.gem).visit(run.start) }
        try context.save()
        return o
    }

    /// Deletes an outing, its recording, and the visit it earned.
    func delete(_ id: UUID) throws {
        guard let o = one(id) else { return }
        if o.reached { let place = o.placeID; try context.fetch(FetchDescriptor<Place>(predicate: #Predicate { $0.id == place })).first?.unvisit(o.start) }
        context.delete(o)
        try context.save()
    }
}
