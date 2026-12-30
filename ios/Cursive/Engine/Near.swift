import CoreLocation
import Foundation
import os

/// Which places near you are worth going to: chosen once, by one rule, for Home, the best mornings, the widget and the
/// messages. Near ones first, the ones everybody knows among them, a mix of kinds, nothing past the drive you allow.
@MainActor enum Near {
    /// Everything known around a point, before anything is chosen.
    struct Pool: Sendable {
        var all: [Gem]
        /// Our own server could not be asked.
        var failure: PlacesError?
        /// Outside the United States, where our own list has nothing.
        var foreign = false
    }

    // MARK: What a place is worth

    /// About how long the drive is, from the straight line alone: for the first choice only, never shown. Close for a drive
    /// on wide roads (measured from San Jose: Hakone Gardens 19 to 23 minutes, Seabright Beach 39 to 49); a mountain road
    /// takes up to twice as long (Copernicus Peak 60), which only the real drive tells.
    nonisolated static func guess(_ metres: Double) -> Double { let km = metres / 1_000; return (8 + min(km, 40) + max(0, km - 40) * 0.75) * 60 }

    /// 0 to 1: how near it is within the drive allowed, how many people read about it, how good our list finds it, and
    /// whether there is a photo.
    nonisolated static func worth(_ c: Candidate, within: Radius, drive: Double? = nil) -> Double {
        let close = max(0, 1 - (drive ?? guess(c.metres)) / within.seconds)
        // A hundred readers a day is as well known as it needs to be. A page nobody has counted yet is worth a little.
        let known = min(1, log10(1 + max(0, c.reads ?? (c.famous ? 3 : 0))) / 2)
        // A lawn between houses is no place to drive to, unless people know it.
        let small = [.park, .garden, .place].contains(c.kind) && !Abroad.large(c.name), quality = small && known < 0.5 ? min(c.quality, 0.6) : c.quality
        let fine = min(1, max(0, (quality - 0.4) / 0.55))
        let photo = c.photoFile.map { Photos.shows($0) ? 0.15 : 0.06 } ?? 0
        return 0.35 * close + 0.3 * known + 0.2 * fine + photo - (small && quality < 0.7 ? known < 0.4 ? 0.3 : 0.1 : 0) - plain(c.kind)
    }
    /// What one passes on the way rather than drives to.
    private nonisolated static func plain(_ k: Kind) -> Double {
        switch k {
        case .bridge: 0.15
        case .historicSite, .river, .wetland, .spring: 0.1
        case .pier: 0.08
        // A long one has its pin somewhere along it.
        case .trail: 0.12
        default: 0
        }
    }

    /// Kinds that feel alike, so that a list is not nine summits.
    nonisolated static func family(_ k: Kind) -> Int {
        switch k {
        case .peak, .volcano, .view: 0
        case .beach, .cape, .island, .lighthouse, .pier: 1
        case .waterfall, .lake, .river, .swim, .spring, .hotSpring, .wetland, .geyser: 2
        case .park, .nationalPark, .natureReserve, .garden: 3
        case .trail, .canyon, .arch, .cave: 4
        default: 5
        }
    }

    /// The best ones, each further one of a family and each one beside another worth a little less. A place without a photo
    /// only where there are too few with one.
    nonisolated static func pick(_ all: [Gem], count: Int, liked: Set<Taste> = [], worth: (Gem) -> Double) -> [Gem] {
        let kinds = liked.reduce(into: Set<Kind>()) { $0.formUnion($1.kinds) }
        let bare = all.count { $0.candidate.photoFile != nil } < count ? 0.1 : 0.4
        var left = all.map { (gem: $0, worth: worth($0) + (kinds.contains($0.kind) ? 0.08 : 0) - ($0.candidate.photoFile == nil ? bare : 0)) }, out: [Gem] = [], used: [Int: Int] = [:]
        func now(_ x: (gem: Gem, worth: Double)) -> Double {
            let n = used[family(x.gem.kind)] ?? 0, beside = out.contains { metres($0, x.gem) < 3_000 }
            return x.worth - 0.05 * Double(n) - (n >= 4 ? 0.3 : 0) - (beside ? 0.12 : 0)
        }
        while out.count < count, let i = left.indices.max(by: { now(left[$0]) < now(left[$1]) }) {
            let g = left.remove(at: i).gem
            out.append(g); used[family(g.kind), default: 0] += 1
        }
        return out
    }
    nonisolated static func metres(_ a: Gem, _ b: Gem) -> Double {
        CLLocation(latitude: a.candidate.latitude, longitude: a.candidate.longitude).distance(from: CLLocation(latitude: b.candidate.latitude, longitude: b.candidate.longitude))
    }

    /// A place that came from Apple Maps, by its id: neither from our server nor from the app's own list.
    nonisolated static func apples(_ id: String) -> Bool { !id.hasPrefix("osm:") && !id.hasPrefix("wd:") && id.wholeMatch(of: /Q\d+/) == nil }

    /// Whether two names mean one place: "Mission Peak" and "Mission Peak Regional Preserve", "Rancho San Antonio County Park"
    /// and "Rancho San Antonio Open Space Preserve". But "Yerba Buena Gardens" is not Yerba Buena Island.
    nonisolated static func alike(_ a: [String], _ b: [String]) -> Bool {
        let same = zip(a, b).prefix { $0 == $1 }.count, one = a.dropFirst(same), two = b.dropFirst(same)
        guard same >= 2 else { return false }
        return one.allSatisfy(land.contains) && two.allSatisfy(land.contains) || one.isEmpty && two.allSatisfy { land.contains($0) || part.contains($0) } || two.isEmpty && one.allSatisfy { land.contains($0) || part.contains($0) }
    }
    /// What kind of land it is, and what of it.
    private nonisolated static let land: Set<String> = ["park", "county", "regional", "state", "city", "open", "space", "preserve", "reserve", "nature", "natural", "recreation", "recreational", "area", "national", "monument", "wildlife", "refuge", "wilderness", "forest", "seashore", "redwoods"]
    private nonisolated static let part: Set<String> = ["summit", "peak", "east", "west", "north", "south", "lighthouse", "light", "station", "point", "trailhead", "overlook", "lookout", "viewpoint", "vista", "beach"]

    /// One of each place: "Mission Peak" and "Mission Peak Regional Preserve" are one trip. The first list's stays, with what
    /// the other one knows; but a bare point ("Alum Rock", a rock) gives way to the park around it ("Alum Rock Park").
    nonisolated static func one(_ ours: [Gem], _ theirs: [Gem]) -> [Gem] {
        var out: [Gem] = [], names: [[String]] = []
        /// Which of them begin with these two words: some hundred places, and not each against each.
        var known: [ArraySlice<String>: [Int]] = [:]
        for g in ours + theirs {
            let words = PlaceSearch.words(g.name), start = words.prefix(2)
            guard let i = known[start]?.first(where: { i in
                guard names[i] == words || words.count >= 2 && alike(names[i], words) else { return false }
                return metres(out[i], g) < (names[i] == words ? 30_000 : 6_000)
            }) else { known[start, default: []].append(out.count); out.append(g); names.append(words); continue }
            var kept = out[i], other = g
            if kept.candidate.photoFile == nil, !kept.candidate.famous, other.candidate.quality > kept.candidate.quality { swap(&kept, &other) }
            kept.candidate.fine = max(kept.candidate.quality, other.candidate.quality)
            kept.candidate.reads = [kept.candidate.reads, other.candidate.reads].compactMap { $0 }.max()
            kept.candidate.famous = kept.candidate.famous || other.candidate.famous
            kept.candidate.ele = kept.candidate.ele ?? other.candidate.ele
            if let file = other.candidate.photoFile, kept.candidate.photoFile.map({ !Photos.shows($0) && Photos.shows(file) }) ?? true {
                kept.candidate.photoFile = file; kept.candidate.photoAuthor = other.candidate.photoAuthor; kept.candidate.photoLicense = other.candidate.photoLicense
                kept.candidate.photo = max(kept.candidate.photo, other.candidate.photo); kept.shot = other.shot
            }
            // Apple Maps has a park where one enters it, the others have its middle.
            if apples(other.id), !apples(kept.id) { kept.candidate.latitude = other.candidate.latitude; kept.candidate.longitude = other.candidate.longitude; kept.candidate.metres = other.candidate.metres; kept.candidate.gate = true }
            kept.area = kept.area ?? other.area
            out[i] = kept; names[i] = PlaceSearch.words(kept.name)
        }
        return out
    }

    // MARK: What there is

    private static var kept: [String: (at: Date, job: Task<Pool, Never>)] = [:]

    /// Everything within the straight line of this drive. Asked once for a point, whoever wants it, and kept for half an hour.
    static func pool(around here: CLLocation, within: Radius, api: PlacesAPI, maps: Bool = true) async -> Pool {
        let key = "\(Int(here.coordinate.latitude * 200)) \(Int(here.coordinate.longitude * 200)) \(within.minutes) \(maps) \(Tongue.code) \(api.base?.host() ?? "")"
        if let k = kept[key], k.at > .now - 1_800 { return await k.job.value }
        let job = Task { await look(around: here, within: within, api: api, maps: maps) }
        kept[key] = (.now, job)
        let pool = await job.value
        // An answer without our own places, or none at all, is asked again next time.
        if pool.failure != nil || pool.all.isEmpty { kept[key] = nil }
        return pool
    }
    /// Asked anew, by hand or by a test.
    static func forget() { kept = [:] }

    private static func look(around here: CLLocation, within: Radius, api: PlacesAPI, maps: Bool) async -> Pool {
        started = .now; steps = []
        func ask(_ km: Double, _ kinds: [Kind]?) async throws -> [PlaceRow] {
            try await api.search(.init(near_lat: here.coordinate.latitude, near_lon: here.coordinate.longitude, radius_km: km, kinds: kinds.map { $0.flatMap(\.server) }, hidden_first: false, photo_only: kinds == nil, lim: 30))
        }
        // The server sends its thirty best of a circle, and knows what no article tells of. So a small circle, with the summits,
        // the water and the parks each for themselves, else thirty lawns stand before a lookout; and once the whole one. What
        // people know farther out is in the app's own list.
        let whole = within.line / 1_000, near = whole > 40 ? min(35, whole / 2) : whole
        async let known = Known.around(here, radius: within.line)
        let groups: [[Kind]?] = [nil, [.peak, .volcano, .view], [.beach, .cape, .island, .lighthouse, .waterfall, .lake, .canyon, .arch, .cave, .hotSpring], [.park, .natureReserve, .garden, .trail]]
        async let foreign = maps ? Abroad.foreign(here) : false
        async let parks = maps ? Abroad.parks(around: here, radius: within.line) : []
        let asked = groups.map { kinds in Task { try await ask(near, kinds) } } + (whole > near ? [Task { try await ask(whole, nil) }] : [])
        var rows: [PlaceRow] = [], failure: PlacesError?, answers = 0
        for task in asked {
            do { let got = try await task.value; answers += 1; for r in got where !rows.contains(where: { $0.id == r.id }) { rows.append(r) } }
            catch { failure = failure ?? (error as? PlacesError ?? .unreachable) }
        }
        if answers > 0 { failure = nil }
        var ours = rows.map(Feed.gem).filter { !Feed.indoors($0.name) }
        for i in ours.indices { ours[i].candidate.metres = CLLocation(latitude: ours[i].candidate.latitude, longitude: ours[i].candidate.longitude).distance(from: here) }
        step("ours \(ours.count)")
        let out = await foreign, listed = await known
        var theirs: [Gem] = []
        if failure != .offline { theirs = out || maps && ours.isEmpty ? await Abroad.places(around: here, radius: min(within.line, 100_000), kinds: Abroad.wide + [.trail, .nationalPark, .park], count: 40) : await parks }
        let all = await together(ours, listed, theirs).filter { $0.candidate.metres <= within.line }
        step("all \(all.count), \(listed.count) of the list, \(theirs.count) of Apple's")
        #if DEBUG
        // What there was to choose from, for looking at the choice by hand.
        try? JSONEncoder().encode(all.map(\.candidate)).write(to: URL.cachesDirectory.appending(path: "near-\(within.minutes).json"))
        #endif
        return Pool(all: all, failure: failure, foreign: out)
    }

    /// Off the main thread: some hundred names, each against each.
    @concurrent private nonisolated static func together(_ ours: [Gem], _ known: [Gem], _ theirs: [Gem]) async -> [Gem] { one(one(ours, known), theirs) }

    // MARK: The choice

    struct Choice: Sendable {
        /// The nearest by road first.
        var best: [Gem]
        /// What else there is, for the map.
        var rest: [Gem]
        /// How far it had to look, when that is farther than was asked.
        var widened: Radius?
    }
    private static let log = Logger(subsystem: "app.cursive.prototype", category: "feed")
    /// How long each part took. In Debug also in a file: the simulator's log does not show these lines.
    private static var started = Date.now, steps: [String] = []
    private static func step(_ s: String) {
        let line = String(format: "%.2f ", Date.now.timeIntervalSince(started)) + s
        log.debug("near \(line, privacy: .public)")
        #if DEBUG
        steps.append(line); try? steps.joined(separator: "\n").write(to: URL.cachesDirectory.appending(path: "near-times.txt"), atomically: true, encoding: .utf8)
        #endif
    }
    /// Too few to choose from: it looks one step farther by itself, and says so.
    static let few = 5

    /// The best places within this drive of a point. `from`: where the ways start, else where the person is, when they are
    /// not too far from it.
    static func choose(around here: CLLocation, from: CLLocation? = nil, within: Radius = .chosen, count: Int = 10, only: Set<Kind>? = nil, api: PlacesAPI, maps: Bool = true, roads: Roads = .shared) async throws -> Choice {
        var radius = within, choice = Choice(best: [], rest: [])
        let start = from ?? Here.start(for: here), home = start.distance(from: here) < 2_000
        while true {
            let pool = await pool(around: here, within: radius, api: api, maps: maps)
            if pool.all.isEmpty, let failure = pool.failure { throw failure }
            let all = pool.all.filter { only?.contains($0.kind) ?? true }
            func worth(_ g: Gem) -> Double { Self.worth(g.candidate, within: radius, drive: home ? roads.way(to: g.id)?.seconds : nil) }
            // Half as many again as are shown: some turn out to be farther by road than they look.
            let first = pick(all.filter { guess($0.candidate.metres) <= radius.seconds * 1.15 }, count: count + count / 2 + 1, liked: Taste.chosen, worth: worth)
            step("chosen")
            await roads.measure(first, from: start, within: 3)
            step("drives \(first.count { roads.way(to: $0.id) != nil }) of \(first.count)")
            // A tenth over is still the drive that was asked for: no one knows it to the minute.
            let near = home ? first.filter { (roads.way(to: $0.id)?.seconds ?? guess($0.candidate.metres)) <= radius.seconds * 1.1 && !roads.apart.contains($0.id) } : first
            choice.best = by(road: pick(near, count: count, liked: Taste.chosen, worth: worth), roads)
            // A tile without a photo is half a tile: they are left to the map as soon as there are enough others.
            let seen = choice.best.filter { $0.candidate.photoFile != nil }
            if seen.count > few { choice.best = seen }
            // Photos from an earlier look, where the list only names them.
            for i in choice.best.indices where choice.best[i].shot == nil { choice.best[i].shot = Photos.cached(choice.best[i].candidate) }
            choice.rest = Array(all.filter { g in !choice.best.contains { $0.id == g.id } }.sorted { $0.candidate.metres < $1.candidate.metres }.prefix(24))
            #if DEBUG
            for g in choice.best { log.debug("near \(g.name, privacy: .public) | \(roads.say(g), privacy: .public) | line \(Int(g.candidate.metres / 1_000)) km, reads \(g.candidate.reads ?? -1, format: .fixed(precision: 1)), worth \(worth(g), format: .fixed(precision: 2)), photo \(g.candidate.photoFile ?? "-", privacy: .public)") }
            #endif
            guard choice.best.count < few, let wider = radius.wider else { return choice }
            radius = wider; choice.widened = wider
        }
    }
    /// The nearest first, by the road where it is known.
    static func by(road list: [Gem], _ roads: Roads = .shared) -> [Gem] {
        func far(_ g: Gem) -> Double { roads.way(to: g.id)?.seconds ?? guess(g.candidate.metres) }
        return list.enumerated().sorted { (far($0.element), $0.offset) < (far($1.element), $1.offset) }.map(\.element)
    }
}
