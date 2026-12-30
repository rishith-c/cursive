import CoreLocation
import Observation
import UIKit

/// The best mornings around the phone, or around a typed town: what Home and its page show.
@MainActor @Observable final class Mornings {
    struct Centre: Equatable {
        var location: CLLocation
        /// nil: near the person.
        var town: String?
        var zone: TimeZone
    }
    enum State: Equatable {
        case looking
        /// One sentence; with `again`, Try again under it.
        case stopped(String, again: Bool)
        case found(BestMornings.Ranked, Centre, now: Date)
    }
    private(set) var state = State.looking
    /// Said under the field when a typed town could not be had.
    private(set) var townProblem: String?
    /// The town looked at; nil is near the person.
    private(set) var town: String?
    private var typed: (location: CLLocation, name: String, zone: TimeZone?)?
    private var asked = 0
    /// When the answer on screen came.
    private var at: Date?
    /// The language it was said in: another one asks again.
    private var tongue = Tongue.code
    /// How long an answer stands before it is asked again, and how long the last one is still worth showing meanwhile.
    nonisolated static let fresh: TimeInterval = 1_800, worth: TimeInterval = 6 * 3_600
    let source: MorningsSource

    init(source: MorningsSource = .live) { self.source = source }

    /// The last answer at once, so Home opens on a morning and not on a wait; then a new one when that is half an hour old.
    func refresh() async {
        if asked == 0, at == nil, let kept = Kept.read(), let ranked = kept.ranked(at: Clock.now) {
            state = .found(ranked, kept.centre, now: Clock.now); at = kept.at; tongue = Tongue.code
        }
        // Left open for hours or days: the mornings that have passed go, and an answer too old does not stand for the next one.
        else if case .found(let ranked, let centre, let then) = state, let at {
            if let left = ranked.standing(since: at, now: Clock.now) { if left != ranked { state = .found(left, centre, now: then) } } else { state = .looking }
        }
        if let at, tongue == Tongue.code, Clock.now.timeIntervalSince(at) < Self.fresh, case .found(_, let centre, let then) = state, Calendar.current.isDate(then, inSameDayAs: Clock.now) {
            // Still true, unless the person has gone somewhere else since: then these are the mornings of another place.
            guard town == nil, let here = await source.here(), here.distance(from: centre.location) > 5_000 else { return }
        }
        await load(quietly: true)
    }

    /// The first answer, for a page that may be open before Home was.
    func begin() async { if asked == 0, at == nil { await refresh() } }

    /// Another town, or back to near the person with an empty name.
    func choose(_ name: String) async {
        townProblem = nil
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { typed = nil; town = nil; await load(); return }
        guard let found = await source.town(name) else {
            townProblem = await source.online() ? tr("\(name) was not found. Try another town.") : Finder.noConnection
            return
        }
        typed = found; town = found.name
        await load()
    }

    /// `quietly`: what is on screen stays until there is something better, also when the new answer never comes.
    func load(quietly: Bool = false) async {
        asked += 1
        let mine = asked
        let had: Bool = if case .found = state { true } else { false }
        if !(quietly && had) { state = .looking }
        func say(_ s: State) {
            guard mine == asked else { return }
            if case .stopped = s, quietly, had { return }
            state = s
        }
        let location: CLLocation
        if let typed { location = typed.location }
        else if let here = await source.here() { location = here }
        else { say(.stopped(tr("Where are you? Type a town to see its best mornings."), again: false)); return }
        let now = Clock.now, spoken = Tongue.code, coordinate = location.coordinate
        let zone = typed == nil ? TimeZone.current : typed?.zone ?? BestMornings.zone(lat: coordinate.latitude, lon: coordinate.longitude, at: now)
        let places: [Gem]
        do { places = try await source.places(location) }
        catch {
            say(.stopped(error as? PlacesError == .offline ? tr("You are offline, so there is no forecast to rank.") : tr("Places could not be reached just now."), again: true)); return
        }
        guard mine == asked else { return }
        if places.isEmpty { say(.stopped(town.map { tr("No places are known near \($0) yet.") } ?? tr("No places are known near you yet."), again: false)); return }
        async let height = source.ground(location)
        let forecasts = await Forecasts.shared.hours(for: places, from: source.sky(), now: now)
        let ground = await height
        let drives = places.reduce(into: [String: Double]()) { $0[$1.id] = Roads.shared.way(to: $1.id)?.seconds }
        guard var ranked = BestMornings.rank(places: places, forecasts: forecasts, now: now, zone: zone, ground: ground, drives: drives) else {
            // The forecast came, but the sun does not rise in these days: asking again would not change that.
            if !forecasts.isEmpty { say(.stopped(tr("Nothing stands out"), again: false)); return }
            say(.stopped(await source.online() ? tr("Forecast unavailable") : tr("You are offline, so there is no forecast to rank."), again: true)); return
        }
        let centre = Centre(location: location, town: town, zone: zone)
        // The photos already had, so none goes blank while it is fetched again.
        if case .found(let before, _, _) = state { for m in before.list + before.all + before.each { if let shot = m.gem.shot, !shot.waiting { ranked.show(shot, for: m.gem.id) } } }
        say(.found(ranked, centre, now: now))
        guard mine == asked else { return }
        at = now; tongue = spoken
        if typed == nil { Kept(ranked, centre, at: now).write(); Glances.saw(ranked, at: now) }
        // The photos come after the words, in the order they are looked at. One for each place, however often it is listed.
        var done: Set<String> = []
        for m in ranked.list.prefix(1) + ranked.each + ranked.list + ranked.all where done.insert(m.gem.id).inserted && m.gem.candidate.photoFile != nil {
            if let shot = ranked.shot(of: m.gem.id), !shot.waiting { continue }
            guard mine == asked else { return }
            guard let shot = await Photos.fetch(m.gem.candidate, width: Photos.width(for: 402, scale: UITraitCollection.current.displayScale), ahead: done.count == 1) else { continue }
            ranked.show(shot, for: m.gem.id)
            say(.found(ranked, centre, now: now))
        }
        if mine == asked, typed == nil { Kept(ranked, centre, at: now).write(); Glances.saw(ranked, at: now) }
    }

    /// The best morning this phone knows of already, for Siri: nothing is asked for. Nil when none is kept, or what is kept is too old.
    struct Best { var morning: BestMornings.Morning, zone: TimeZone, poor: Bool }
    static func best(at now: Date) -> Best? {
        guard let kept = Kept.read(), let r = kept.ranked(at: now), let first = r.list.first else { return nil }
        return Best(morning: first, zone: kept.centre.zone, poor: r.poor)
    }

    /// The last answer near the person, on the phone only.
    private struct Kept: Codable {
        var ranked: BestMornings.Ranked, lat: Double, lon: Double, zone: String, at: Date, tongue: String?
        init(_ r: BestMornings.Ranked, _ c: Centre, at: Date) { ranked = r; lat = c.location.coordinate.latitude; lon = c.location.coordinate.longitude; zone = c.zone.identifier; self.at = at; tongue = Tongue.code }
        var centre: Centre { Centre(location: CLLocation(latitude: lat, longitude: lon), town: nil, zone: TimeZone(identifier: zone) ?? .current) }
        /// What still stands of it; nil in another language.
        func ranked(at now: Date) -> BestMornings.Ranked? {
            tongue == Tongue.code ? ranked.standing(since: at, now: now) : nil
        }
        static var file: URL? {
            #if DEBUG
            // Pictures and tests always start from their own made-up skies.
            if ProcessInfo.processInfo.arguments.count > 1 || NSClassFromString("XCTestCase") != nil { return nil }
            #endif
            return URL.cachesDirectory.appending(path: "mornings.json")
        }
        static func read() -> Kept? { file.flatMap { try? JSONDecoder().decode(Kept.self, from: Data(contentsOf: $0)) } }
        func write() { if let f = Self.file { try? JSONEncoder().encode(self).write(to: f, options: .atomic) } }
    }
}

extension BestMornings.Ranked {
    /// Without the mornings that have passed. Nil when the answer, from `at`, is too old, or when none is left.
    func standing(since at: Date, now: Date) -> Self? {
        guard (0..<Mornings.worth).contains(now.timeIntervalSince(at)) else { return nil }
        var r = self
        r.list.removeAll { $0.date < now }; r.all.removeAll { $0.date < now }; r.each.removeAll { $0.date < now }
        return r.list.isEmpty ? nil : r
    }
    func shot(of id: String) -> Shot? { (list + all + each).first { $0.gem.id == id && $0.gem.shot != nil }?.gem.shot }
    /// One photo for a place wherever it is listed.
    mutating func show(_ shot: Shot, for id: String) {
        for i in list.indices where list[i].gem.id == id { list[i].gem.shot = shot }
        for i in all.indices where all[i].gem.id == id { all[i].gem.shot = shot }
        for i in each.indices where each[i].gem.id == id { each[i].gem.shot = shot }
    }
}
