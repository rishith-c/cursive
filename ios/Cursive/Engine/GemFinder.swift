import CoreLocation
import MapKit
import Network
import UIKit

/// A place worth going to, ready to show.
struct Gem: Identifiable, Hashable, Codable, Sendable {
    var candidate: Candidate
    var area: String?
    var shot: Shot?
    var id: String { candidate.id }
    var name: String { candidate.name.bare }
    var kind: Kind { candidate.kind }
    var coordinate: CLLocationCoordinate2D { .init(latitude: candidate.latitude, longitude: candidate.longitude) }
    /// The straight line, which is only ever said as "away". Empty while it is not known.
    var distance: String { candidate.metres > 0 ? Gem.distance(candidate.metres) : "" }
    /// A distance in miles or kilometres, never feet or metres: beside a height, "1,450 ft" read as one.
    static func distance(_ metres: Double) -> String {
        let miles = Locale.current.measurementSystem != .metric, far = metres / (miles ? 1_609.344 : 1_000)
        return Measurement(value: max(0.1, far), unit: miles ? UnitLength.miles : UnitLength.kilometers)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(far < 9.95 ? 0...1 : 0...0))))
    }
    /// "2,572 ft": said only of tops and viewpoints, where it is the height you stand at (a lighthouse's ground is not
    /// its height).
    var height: String? {
        // A height under 30 m says nothing about the view ("Mesquite Knoll · 0 ft high", Houston, 2026-12-21).
        guard [.peak, .volcano, .view].contains(kind), let ele = candidate.ele, ele >= 30 else { return nil }
        return Optional(ele).map { m in
            let feet = Locale.current.measurementSystem == .us
            return Measurement(value: feet ? m / 0.3048 : m, unit: feet ? UnitLength.feet : UnitLength.meters)
                .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))))
        }
    }
    /// A link anyone can open, in Apple Maps on a Mac or iPhone or in a browser.
    var mapsLink: URL {
        var c = URLComponents(string: "https://maps.apple.com/")!
        c.queryItems = [.init(name: "q", value: name), .init(name: "ll", value: "\(candidate.latitude),\(candidate.longitude)")]
        return c.url!
    }
}

extension String {
    /// A place's own name, without what a map adds in brackets to tell two of them apart: "Black Mountain (Milpitas)".
    var bare: String {
        guard contains(where: { "(（[".contains($0) }) else { return self }
        let bare = replacing(/\s*[(（\[][^()（）\[\]]*[)）\]]/, with: "").trimmingCharacters(in: .whitespaces)
        return bare.isEmpty ? self : bare
    }
}
extension String {
    /// Words somebody else typed, without what would change the sentence they stand in: line breaks, the signs that turn
    /// the direction of writing, and our own mark for the second meaning of a word (`Tongue`).
    var plain: String {
        guard contains("##") || unicodeScalars.contains(where: Self.turns) else { return self }
        var kept = String.UnicodeScalarView(); kept.append(contentsOf: unicodeScalars.filter { !Self.turns($0) })
        return String(kept).replacing(/##+/, with: "").trimmingCharacters(in: .whitespaces)
    }
    /// Whether there is anything to see in it. Unicode has letters without a shape, and U+2800 is an empty braille sign.
    var canBeSeen: Bool { unicodeScalars.contains { !$0.properties.isWhitespace && !$0.properties.isDefaultIgnorableCodePoint && $0.value != 0x2800 } }
    private static func turns(_ u: Unicode.Scalar) -> Bool { u.properties.generalCategory == .control || (0x2028...0x202E).contains(u.value) || (0x2066...0x2069).contains(u.value) }
}
/// A place's name without brackets, also in a plan an older version made or a friend sent.
@propertyWrapper struct Bare: Codable, Hashable, Sendable {
    private var name: String
    var wrappedValue: String { get { name } set { name = newValue.bare } }
    init(wrappedValue: String) { name = wrappedValue.bare }
    init(from decoder: any Decoder) throws { name = try decoder.singleValueContainer().decode(String.self).bare }
    func encode(to encoder: any Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(name) }
}

/// Finds gems in our own places database (docs/brief-v1.md 5A3).
@MainActor final class GemFinder {
    /// Apple's own things behind places from its maps, for its Maps app and Look Around.
    private static var items: [String: MKMapItem] = [:]
    static func keep(_ item: MKMapItem, _ id: String) { items[id] = item }
    private var shots: [String: Shot?] = [:]
    /// Why the last search found nothing, if it could not ask.
    private(set) var problem: PlacesError?
    /// After a search that found nothing within its reach: the nearest place of those kinds.
    private(set) var nearest: Gem?
    /// What happened to each photo search, for the debug dump.
    private(set) var photoLog: [String] = []
    private(set) var foundCount = 0

    /// The places in reach, in the wish's order. `dressed`: with their photos, land and towns too; otherwise straight from
    /// the database, so an ask can show its rows at once and `dress` them in place after.
    func find(around here: CLLocation, radius: Double, kinds: [Kind], count: Int = 20, dressed: Bool = true) async -> [Gem] {
        problem = nil; nearest = nil
        let server = kinds.flatMap(\.server)
        func ask(_ km: Double, _ lim: Int) async throws -> [Gem] {
            return try await PlacesAPI.live.search(.init(near_lat: here.coordinate.latitude, near_lon: here.coordinate.longitude, radius_km: km, kinds: server, lim: lim))
                .map { Gem(candidate: Candidate($0), area: nil, shot: Photos.cached(Candidate($0))) }
                .filter { kinds.contains($0.kind) }
                .filter { here.distance(from: CLLocation(latitude: $0.candidate.latitude, longitude: $0.candidate.longitude)) <= km * 1_000 }
        }
        var gems: [Gem] = []
        if !server.isEmpty {
            async let out = Abroad.foreign(here)
            do { gems = try await ask(radius / 1_000, 30) } catch { problem = error as? PlacesError ?? .unreachable }
            // Our list is of the United States; the rest of the world is on Apple's maps, also beside the border and while our server is away.
            if problem != .offline {
                let foreign = await out
                if foreign || gems.isEmpty {
                    let abroad = await Abroad.places(around: here, radius: radius, kinds: kinds, count: count)
                    gems = abroad + Abroad.others(gems, than: abroad)
                }
            }
            if !gems.isEmpty { problem = nil }
            else if problem == nil { do { nearest = try await ask(500, 1).first } catch { problem = error as? PlacesError ?? .unreachable } }
        }
        foundCount = gems.count
        let kept = Array(Feed.lead(gems).prefix(count))
        return dressed ? await dress(kept) : kept
    }

    /// Photos, land for the first four without one, and each place's town; the order is kept.
    func dress(_ kept: [Gem]) async -> [Gem] {
        // The photos the database names, small, side by side.
        var shot: [String: Shot] = [:]
        await withTaskGroup(of: (String, Shot?).self) { g in
            for gem in kept where (gem.shot?.waiting ?? true) && gem.candidate.photoFile != nil { g.addTask { (gem.id, await Photos.fetch(gem.candidate, width: 500, ahead: true)) } }
            for await (id, s) in g { if let s { shot[id] = s } }
        }
        // A place without a photo, or whose photo did not come, shows its land in the row's shape.
        // Side by side: one after another, four reliefs took most of an ask (23 s in New York, 2026-12-21).
        let bare = kept.prefix(4).filter { shot[$0.id] == nil && $0.shot == nil }.map(\.candidate)
        let making = bare.map { c in Task { (c.id, await self.shot(for: c)) } }
        for t in making { let (id, s) = await t.value; if let s { shot[id] = s } }
        return await placed(kept.map { g in var g = g; g.shot = shot[g.id] ?? g.shot; return g })
    }

    /// Our places carry no town: ask Apple Maps where they are.
    private func placed(_ list: [Gem]) async -> [Gem] {
        var gems = list
        let points = gems.indices.filter { gems[$0].area == nil }.map { ($0, CLLocation(latitude: gems[$0].candidate.latitude, longitude: gems[$0].candidate.longitude)) }
        await withTaskGroup(of: (Int, String?).self) { g in
            for (i, point) in points {
                g.addTask {
                    guard let request = MKReverseGeocodingRequest(location: point), let item = try? await request.mapItems.first else { return (i, nil) }
                    return (i, item.addressRepresentations?.cityWithContext ?? item.addressRepresentations?.regionName)
                }
            }
            for await (i, area) in g { if let area { gems[i].area = area } }
        }
        return gems
    }

    /// The best photo of a place, kept on this phone: Wikimedia Commons first, Apple Look Around as the fallback, else none.
    func shot(for c: Candidate) async -> Shot? {
        if let known = shots[c.id] { return known }
        let key = c.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
        // ".own": picked since a photo has to name its place; picks from before are made again.
        let meta = Photos.folder.appending(path: key + ".own.json")
        if let kept = Self.kept(meta) { shots[c.id] = kept; return kept }
        // The photo our database names; without one, in town the street. Outdoors the page shows the land itself.
        var shot = await Photos.fetch(c, width: 500)
        if shot == nil, !Kind.outdoors.contains(c.kind) { shot = await lookAround(c, key: key) }
        try? FileManager.default.createDirectory(at: Photos.folder, withIntermediateDirectories: true)
        // Only a picture is kept: "none" may just mean the network was away, and must not hide the photo for two weeks.
        guard let shot else { return nil }
        try? JSONEncoder().encode(shot).write(to: meta, options: .atomic)
        shots[c.id] = shot
        return shot
    }

    /// The picture kept for a place in the last 14 days. A "none" and a drawn relief kept by an earlier version do not count.
    nonisolated static func kept(_ meta: URL) -> Shot? {
        guard let date = (try? meta.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
              Date.now.timeIntervalSince(date) < 14 * 86_400, let data = try? Data(contentsOf: meta),
              let s = try? JSONDecoder().decode(Shot.self, from: data) else { return nil }
        return s.source != .terrain ? s : nil
    }

    #if DEBUG
    /// Discover's old sky photo, for the header's own tests only (`-header`).
    func header() async -> Shot? {
        let file = Curated.sky
        let key = "sky-" + String(file.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init).prefix(40))
        let store = "headerShot-" + key
        if let data = UserDefaults.standard.data(forKey: store), let shot = try? JSONDecoder().decode(Shot.self, from: data),
           FileManager.default.fileExists(atPath: Photos.folder.appending(path: shot.file).path) { return shot }
        var r = URLRequest(url: Curated.url(file), timeoutInterval: 20)
        r.setValue("Cursive-prototype/0.1 (iOS app)", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: r), let image = try? Photos.parseCommons(data).first else { return nil }
        var t = URLRequest(url: image.thumb ?? image.url, timeoutInterval: 30)
        t.setValue("Cursive-prototype/0.1 (iOS app)", forHTTPHeaderField: "User-Agent")
        guard let (bytes, _) = try? await URLSession.shared.data(for: t), let cg = Photos.image(bytes),
              let shot = save(bytes, cg, key: key, source: .commons, credit: image.credit, page: image.page, quality: 1) else { return nil }
        if let encoded = try? JSONEncoder().encode(shot) { UserDefaults.standard.set(encoded, forKey: store) }
        return shot
    }

    #endif

    private func lookAround(_ c: Candidate, key: String) async -> Shot? {
        let request = Self.items[c.id].map { MKLookAroundSceneRequest(mapItem: $0) } ?? MKLookAroundSceneRequest(coordinate: .init(latitude: c.latitude, longitude: c.longitude))
        guard let scene = try? await request.scene else { return nil }
        let options = MKLookAroundSnapshotter.Options()
        options.size = CGSize(width: 1200, height: 1500)
        guard let image = try? await MKLookAroundSnapshotter(scene: scene, options: options).snapshot.image,
              let bytes = image.jpegData(compressionQuality: 0.85), let cg = image.cgImage else { return nil }
        return save(bytes, cg, key: key, source: .lookAround, credit: "Apple Look Around", page: nil, quality: 0.3)
    }

    private func save(_ bytes: Data, _ cg: CGImage, key: String, source: Shot.Source, credit: String?, page: URL?, quality: Double) -> Shot? {
        try? FileManager.default.createDirectory(at: Photos.folder, withIntermediateDirectories: true)
        guard (try? bytes.write(to: Photos.folder.appending(path: key + ".jpg"), options: .atomic)) != nil else { return nil }
        let colours = Photos.palette(Photos.pixels(cg, side: 48).rgb).map(Photos.hex)
        return Shot(file: key + ".jpg", source: source, credit: credit, page: page, colours: colours, quality: quality)
    }

    /// The place as Apple Maps knows it, where it came from there.
    func item(of gem: Gem) -> MKMapItem? { Self.items[gem.id] }
}

/// Where the phone is, once.
@MainActor enum Here {
    static let manager = CLLocationManager()
    /// Where the phone is: a fix from the last ten minutes at once, else a new one. When none comes within `wait`
    /// seconds of location being allowed (coordinator, 2026-12-21: results said "Looking..." for four minutes), or
    /// location is refused: the last place known (the phone's, the last feed's, or a town typed). None: nil, and the
    /// screen asks for a town.
    static func now(wait: Double = 5) async -> CLLocation? {
        if manager.authorizationStatus == .notDetermined {
            guard explained else { return known }
            manager.requestWhenInUseAuthorization()
        }
        let allowed = { [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) }
        if let last = manager.location, last.timestamp > .now - 600, allowed() { return last }
        if [.denied, .restricted].contains(manager.authorizationStatus) { return known }
        enum Got: Sendable { case fix(CLLocation?), late }
        let got = await withTaskGroup(of: Got.self) { g in
            g.addTask {
                do {
                    for try await update in CLLocationUpdate.liveUpdates() {
                        if let location = update.location { return .fix(location) }
                        if update.authorizationDenied || update.authorizationRestricted { return .fix(nil) }
                    }
                } catch {}
                return .fix(nil)
            }
            g.addTask {
                // The clock starts once the person has answered the location question.
                while await undecided { try? await Task.sleep(for: .milliseconds(250)) }
                try? await Task.sleep(for: .seconds(wait))
                return .late
            }
            let first = await g.next() ?? .late
            g.cancelAll()
            return first
        }
        if case .fix(let l?) = got { return l }
        return known
    }
    static let explainedKey = "locationExplained"
    /// False when the first run was skipped before it said why location is wanted: then nothing asks for it on its own,
    /// and the screens ask for a town. True (or never set, as for everyone before the first run) once it has been said.
    static var explained: Bool {
        get { UserDefaults.standard.object(forKey: explainedKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: explainedKey) }
    }
    private static var undecided: Bool { manager.authorizationStatus == .notDetermined }

    static var allowed: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) }

    /// The last place known without a new fix. While location is on, only where the phone really stood: a town typed once
    /// must not make a drive start there. While it is off: the town or address chosen, else the last feed's place.
    static var known: CLLocation? {
        if allowed, let l = manager.location { return l }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-fresh") { return allowed ? nil : chosen }
        #endif
        let last = Feed.load().flatMap { s in !allowed || s.stood == true ? CLLocation(latitude: s.lat, longitude: s.lon) : nil }
        return allowed ? last : chosen ?? last
    }
    /// Where the way to places around `point` starts: where the person is, also when they look around another town; from a
    /// town too far for a day it starts there, as it will on the trip.
    static func start(for point: CLLocation) -> CLLocation {
        if allowed, let l = known, l.distance(from: point) < 300_000 { return l }
        return point
    }

    /// A town or an address typed in when the phone's place is not known.
    static var chosen: CLLocation? {
        get { (UserDefaults.standard.array(forKey: "chosenTown") as? [Double]).flatMap { $0.count == 2 ? CLLocation(latitude: $0[0], longitude: $0[1]) : nil } }
        set { UserDefaults.standard.set(newValue.map { [$0.coordinate.latitude, $0.coordinate.longitude] }, forKey: "chosenTown") }
    }

    /// iOS may give only a rough place, miles off, and then every drive is wrong: the exact one is asked for, once a week.
    static func precise() async {
        guard allowed, manager.accuracyAuthorization == .reducedAccuracy, UserDefaults.standard.double(forKey: "askedPrecise") < Date.now.timeIntervalSince1970 - 7 * 86_400 else { return }
        UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: "askedPrecise")
        try? await manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "Outing")
    }

    /// Finds a typed town with Apple Maps and keeps it; its name as Maps says it.
    static func choose(_ town: String) async -> (CLLocation, String)? {
        guard let found = await find(town) else { return nil }
        chosen = found.location
        return (found.location, found.name)
    }
    /// The same lookup, keeping nothing: for looking at a town without moving there. With its time zone when Maps knows it.
    static func find(_ town: String) async -> (location: CLLocation, name: String, zone: TimeZone?)? {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-offline") { return nil }
        #endif
        guard let request = MKGeocodingRequest(addressString: town), let item = try? await request.mapItems.first else { return nil }
        return (item.location, item.addressRepresentations?.cityName ?? item.name ?? town, item.timeZone)
    }
    /// Whether iOS has a way to the internet now. `-offline` (debug) says no.
    static func online() async -> Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-offline") { return false }
        #endif
        let monitor = NWPathMonitor()
        defer { monitor.cancel() }
        for await path in monitor { return path.status == .satisfied }
        return true
    }
    /// Whether a point is where the phone stands, near enough to name its street: not an approximate place, a typed town, or
    /// the last place known (those carry no accuracy of their own).
    static func exact(_ l: CLLocation, precise: Bool = allowed && manager.accuracyAuthorization == .fullAccuracy, now: Date = .now) -> Bool {
        precise && l.horizontalAccuracy > 0 && l.horizontalAccuracy <= 100 && l.timestamp > now - 600
    }
    /// The street address of a point, in Apple Maps' short form.
    static func address(_ l: CLLocation) async -> String? {
        guard let item = try? await MKReverseGeocodingRequest(location: l)?.mapItems.first else { return nil }
        return item.address?.shortAddress ?? item.address?.fullAddress ?? item.name
    }
}
