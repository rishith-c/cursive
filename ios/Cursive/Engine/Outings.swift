import Foundation
import SwiftData

/// One finished outing, kept on this phone. Only the facts a list needs; the recording itself is in `OutingTrack`,
/// which SwiftData reads the first time `track` is touched, so a list of hundreds stays light.
@Model final class Outing {
    @Attribute(.unique) var id: UUID
    var planID: UUID?
    /// Empty for a workout started with no place chosen. Its name is then its own ("Morning run"), and it stands where it began.
    var placeID: String
    var placeName: String
    var placeKind: String
    var latitude: Double
    var longitude: Double
    /// `OutingKind`: run, walk, hike or ride.
    var kindName: String
    var start: Date
    var end: Date
    /// The name of the phone's time zone where it was made. Nil: brought in, or from before this was kept.
    var zone: String?
    /// Seconds spent moving: pauses are left out.
    var moving: Double
    var metres: Double
    var climb: Double?
    /// Average beats per minute while moving.
    var heart: Double?
    /// The recording came to the place, so it counts as a visit.
    var reached: Bool
    /// Writing to Health was allowed at Finish, and whether it is done. What is wanted and not done is tried again: see
    /// `Outings.dueInHealth`.
    var wantsHealth = false
    var inHealth = false
    /// A watch recorded with the phone, and puts the outing in Health itself.
    var onWatch = false
    /// Kilocalories burnt by moving, where a watch measured them.
    var energy: Double?
    /// The app or the device it was brought in from. Empty: recorded with Cursive.
    var source = ""
    var shotData: Data?
    /// Its best stretches (`Bests`), found once in its recording and kept with the facts. Nil: nobody has looked yet.
    var bestsData: Data?
    @Relationship(deleteRule: .cascade) var track: OutingTrack?

    init(_ run: Run, plan: Plan?, workout: Workout? = nil, reached: Bool) throws {
        let from = run.route.first
        id = run.id; planID = plan?.id
        placeID = plan?.placeID ?? ""; placeName = plan?.placeName ?? run.name; placeKind = plan?.kind.rawValue ?? ""
        latitude = plan?.lat ?? from?.lat ?? 0; longitude = plan?.lon ?? from?.lon ?? 0
        kindName = run.mode; start = run.start; end = run.start + run.elapsed; zone = TimeZone.current.identifier
        moving = run.seconds; metres = run.metres; climb = run.climb; heart = run.heart
        self.reached = reached
        shotData = plan.flatMap { try? JSONEncoder().encode($0.shot) }
        bestsData = Bests(run, to: plan.map { Point(lat: $0.lat, lon: $0.lon) }).data
        track = OutingTrack(run: try Packed.encode(run), plan: try plan.map { try Packed.encode($0) } ?? Packed.encode(workout))
    }

    /// A workout from Health. It came from there, so it is never written back.
    convenience init(_ run: Run, from past: Past) throws {
        try self.init(run, plan: nil, reached: false)
        source = past.source; inHealth = true; zone = nil
        heart = past.heart ?? heart; energy = past.energy
    }

    var kind: OutingKind { OutingKind(rawValue: kindName) ?? .hike }
    var imported: Bool { !source.isEmpty }
    /// What it tells when a workout of the same time comes along.
    var past: Past {
        Past(id: id, kind: kind, start: start, end: end, moving: moving, metres: metres, climb: climb, heart: heart, energy: energy,
             route: latitude != 0 || longitude != 0, source: source)
    }
    /// What a screen calls it: the place, or a workout's own name in the language of now.
    var title: String { placed ? placeName.bare : Tongue.known(placeName) }
    /// It was made to a place, so it can count as a visit and be compared with others there.
    var placed: Bool { !placeID.isEmpty }
    /// Seconds from Start to Finish, pauses included.
    var elapsed: Double { end.timeIntervalSince(start) }
    /// Seconds per metre while moving.
    var pace: Double? { metres >= 10 ? moving / metres : nil }
    var shot: Shot? { shotData.flatMap { try? JSONDecoder().decode(Shot.self, from: $0) } }

    /// The whole recording: `run.route`, `run.trace()` for heights, `run.splits(_:)`, heart rate. Reads the series from disk.
    var run: Run? {
        var run = track.flatMap { try? Packed.decode(Run.self, from: $0.run) }
        run?.zone = zone
        return run
    }
    /// The clock where it was made, as in `Run.local`.
    var local: TimeZone { zone.flatMap(TimeZone.init(identifier:)) ?? .current }
    /// A GPX file of this outing to hand to a share sheet, named by place and day. Nil without a recorded way.
    func gpxFile() throws -> URL? { try run?.gpxFile(placeName) }
    /// The plan it was recorded for, or the workout: one of the two.
    var plan: Plan? { placed ? track.flatMap { try? Packed.decode(Plan.self, from: $0.plan) } : nil }
    var workout: Workout? { placed ? nil : track.flatMap { try? Packed.decode(Workout?.self, from: $0.plan) } }
}

/// The large part of an outing: every sample of the recording, and its plan or its workout. Packed, in files beside the
/// database.
@Model final class OutingTrack {
    @Attribute(.externalStorage) var run: Data
    @Attribute(.externalStorage) var plan: Data
    init(run: Data, plan: Data) { self.run = run; self.plan = plan }
}

extension Run {
    func gpxFile(_ place: String) throws -> URL? {
        guard !route.isEmpty else { return nil }
        let day = start.formatted(Date.ISO8601FormatStyle(timeZone: local).year().month().day()), name = "\(place) \(day)".replacing(/[\/:\\]/, with: "-")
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
        fileprivate mutating func add(_ o: Outing) {
            count += 1; metres += o.metres; moving += o.moving; elapsed += o.elapsed; climb += o.climb ?? 0; reached += o.reached ? 1 : 0
        }
    }
    /// The best of one kind of outing, each looked up only when it is asked for.
    @MainActor struct Records {
        fileprivate let outings: Outings, kind: String
        var longest: Outing? { first(SortDescriptor(\.metres, order: .reverse)) { $0.metres } }
        var highest: Outing? { first(SortDescriptor(\.climb, order: .reverse)) { $0.climb ?? 0 } }
        var longestTime: Outing? { first(SortDescriptor(\.moving, order: .reverse)) { $0.moving } }
        /// From 1 km, so a short test is not a record.
        var fastest: Outing? {
            let kind = kind
            return outings.some(#Predicate { $0.kindName == kind && $0.metres >= 1000 }).min { ($0.pace ?? .infinity) < ($1.pace ?? .infinity) }
        }
        private func first(_ order: SortDescriptor<Outing>, _ value: (Outing) -> Double) -> Outing? {
            let kind = kind
            var d = FetchDescriptor<Outing>(predicate: #Predicate { $0.kindName == kind }, sortBy: [order])
            d.fetchLimit = 1
            return (try? outings.context.fetch(d))?.first { value($0) > 0 }
        }
    }

    /// For `@Query(Outings.newestFirst)` in a screen that should follow changes.
    nonisolated static var newestFirst: FetchDescriptor<Outing> { FetchDescriptor(sortBy: [SortDescriptor(\.start, order: .reverse)]) }

    /// Every outing, newest first.
    func all() -> [Outing] { (try? context.fetch(Self.newestFirst)) ?? [] }
    func one(_ id: UUID) -> Outing? { some(#Predicate { $0.id == id }).first }
    private func some(_ which: Predicate<Outing>) -> [Outing] { (try? context.fetch(FetchDescriptor<Outing>(predicate: which))) ?? [] }

    /// Outings the phone has to write to Health now. With a watch the watch does it, with its own heart rate, and has ten
    /// minutes from the end to say so. They are tried at launch, whenever the app comes to the front and at `nextInHealth`,
    /// until Health has them; Health is asked for the outing's id before each try.
    var dueInHealth: [Outing] {
        let ended = Clock.now - Self.patience
        return some(#Predicate { $0.wantsHealth && !$0.inHealth && $0.source == "" && (!$0.onWatch || $0.end <= ended) })
    }
    /// When the next one is due, while a watch has its ten minutes. Nil when none waits.
    var nextInHealth: Date? {
        let ended = Clock.now - Self.patience
        return some(#Predicate { $0.wantsHealth && !$0.inHealth && $0.onWatch && $0.end > ended }).map { $0.end + Self.patience }.min()
    }
    nonisolated static let patience: TimeInterval = 600
    /// The outings to one place, newest first.
    func at(place placeID: String) -> [Outing] {
        guard !placeID.isEmpty else { return [] }   // workouts from anywhere have no place in common
        var d = Self.newestFirst
        d.predicate = #Predicate { $0.placeID == placeID }
        return (try? context.fetch(d)) ?? []
    }

    /// Totals for each `.weekOfYear`, `.month` or `.year` that has an outing, newest first.
    func totals(by period: Calendar.Component, kind: OutingKind? = nil, calendar: Calendar = .current) -> [Total] {
        var sums: [Date: Total] = [:]
        for o in all() where kind == nil || o.kind == kind {
            guard let start = calendar.dateInterval(of: period, for: o.start)?.start else { continue }
            sums[start, default: Total(start: start)].add(o)
        }
        return sums.values.sorted { $0.start > $1.start }
    }

    /// The week, month or year that `now` is in; nothing in it is a count of 0.
    func total(_ period: Calendar.Component, now: Date, calendar: Calendar = .current) -> Total {
        guard let time = calendar.dateInterval(of: period, for: now) else { return Total(start: now) }
        // By the date where it was made, as the goal and the badges count: two clocks can be more than a day apart.
        let from = time.start - 2 * 86_400, to = time.end + 2 * 86_400
        return some(#Predicate { $0.start >= from && $0.start < to }).filter { let day = $0.effort.day(calendar); return time.start <= day && day < time.end }
            .reduce(into: Total(start: time.start)) { $0.add($1) }
    }

    func records(_ kind: OutingKind) -> Records { Records(outings: self, kind: kind.rawValue) }

    /// Keeps a finished outing, and the visit when it reached its place. The same outing twice is kept once.
    @discardableResult func save(_ run: Run, plan: Plan?, workout: Workout? = nil) throws -> Outing {
        // One that could not be saved is still in the context: found there, it is not on disk yet.
        if let o = one(run.id) { try context.save(); return o }
        let o = try Outing(run, plan: plan, workout: workout, reached: plan.map { run.reached(Point(lat: $0.lat, lon: $0.lon)) } ?? false)
        context.insert(o)
        if o.reached, let plan { context.place(for: plan.gem).visit(run.start) }
        // Another app's copy of it may have come in first: Cursive's own stays.
        let from = o.start, to = o.end, span = o.past.span
        for copy in some(#Predicate { $0.source != "" && $0.start < to && $0.end > from }) where copy.past.span.same(as: span) { context.delete(copy) }
        try context.save()
        return o
    }

    /// Deletes an outing, its recording, and the visit it earned. It does not come back from Health.
    func delete(_ id: UUID) throws {
        guard let o = one(id) else { return }
        let span = o.past.span
        if o.reached { let place = o.placeID; try context.fetch(FetchDescriptor<Place>(predicate: #Predicate { $0.id == place })).first?.unvisit(o.start) }
        context.delete(o)
        try context.save()
        Sent.clean()
        if let file = Self.deletions(context.container) { try? JSONEncoder().encode(Self.deleted(context.container) + [span]).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    }

    // MARK: From Health

    /// How many were brought in.
    var imported: Int { (try? context.fetchCount(FetchDescriptor<Outing>(predicate: #Predicate { $0.source != "" }))) ?? 0 }
    /// Takes brought-in outings away: these, or all of them at once, since one by one thousands would hold up the screen.
    /// That is no deletion to be remembered: they can come again.
    func takeAway(_ ids: [UUID]? = nil) throws {
        if let ids { for o in some(#Predicate { $0.source != "" && ids.contains($0.id) }) { context.delete(o) } }
        else { try context.delete(model: Outing.self, where: #Predicate { $0.source != "" }) }
        try context.save()
    }
    /// What was deleted here: its id and its time, nothing else, in a small file beside the database.
    nonisolated static func deleted(_ container: ModelContainer) -> [Span] {
        deletions(container).flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([Span].self, from: $0) } ?? []
    }
    private nonisolated static func deletions(_ container: ModelContainer) -> URL? { container.configurations.first?.url.appendingPathExtension("deleted") }
}
