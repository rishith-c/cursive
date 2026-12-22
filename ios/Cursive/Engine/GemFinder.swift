import CoreLocation
import MapKit
import UIKit

/// A place worth going to, ready to show.
struct Gem: Identifiable, Hashable, Sendable {
    var candidate: Candidate
    var area: String?
    var shot: Shot?
    var id: String { candidate.id }
    var name: String { candidate.name }
    var kind: Kind { candidate.kind }
    var coordinate: CLLocationCoordinate2D { .init(latitude: candidate.latitude, longitude: candidate.longitude) }
    var distance: String { Gem.distance(candidate.metres) }
    /// A road distance in the phone's own units (miles in the US).
    static func distance(_ metres: Double) -> String {
        Measurement(value: metres, unit: UnitLength.meters).formatted(.measurement(width: .abbreviated, usage: .road))
    }
    var height: String? {
        candidate.ele.map { m in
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

extension Kind {
    /// Apple Maps categories for this kind, if Maps has them.
    var categories: [MKPointOfInterestCategory]? {
        switch self {
        case .view: if #available(iOS 27, *) { [.scenicView, .landmark] } else { [.landmark] }
        case .beach: [.beach]
        case .park: [.park]
        case .cafe: [.cafe]
        case .trail: [.hiking]
        case .nationalPark: [.nationalPark, .nationalMonument]
        case .bakery: [.bakery]
        default: nil
        }
    }
    /// Words to search Apple Maps with when it has no category.
    var words: String? {
        switch self { case .thrift: "thrift store"; case .records: "record store"; case .gear: "outdoor gear store"; default: nil }
    }
    /// OpenStreetMap is asked for these.
    var fromOSM: Bool { [.peak, .view, .waterfall, .hotSpring, .swim, .beach].contains(self) }
    /// How far from a place its photos may have been taken.
    var photoRadius: Int { [.peak, .view, .nationalPark, .beach].contains(self) ? 1_500 : 400 }
}

/// Finds gems with Apple Maps and OpenStreetMap, on this phone. No server of ours.
@MainActor final class GemFinder {
    private var items: [String: MKMapItem] = [:]
    private var shots: [String: Shot?] = [:]
    /// Set when OpenStreetMap could not be reached on the last search.
    private(set) var osmProblem: String?
    private(set) var osmError: String?
    /// What happened to each photo search, for the debug dump.
    private(set) var photoLog: [String] = []
    private(set) var foundCount = 0
    var searchErrors: [String] = []

    /// With `show`, places are handed over one by one as their photos arrive, without waiting for OpenStreetMap or the slowest photo.
    /// Real photos come first; a place with only its 3D relief waits for the end, or fills in when there are hardly any photos.
    /// A place that was shown keeps its spot in the list that is returned, so nothing jumps under a finger.
    func find(around here: CLLocation, radius: Double, kinds: [Kind], count: Int = 20, show: (([Gem]) -> Void)? = nil) async -> [Gem] {
        var found: [Candidate] = []
        let searches = kinds.filter { $0.categories != nil || $0.words != nil }.map { kind in
            Task { @MainActor in
                for item in await self.search(kind, around: here, radius: radius) {
                    guard let name = item.name else { continue }
                    let c = item.location.coordinate
                    let id = item.identifier?.rawValue ?? "\(name)@\(c.latitude),\(c.longitude)"
                    items[id] = item
                    found.append(Candidate(id: id, name: name, kind: kind, metres: item.location.distance(from: here), latitude: c.latitude, longitude: c.longitude))
                }
            }
        }
        osmProblem = nil
        let openStreetMap = Task { @MainActor in
            guard kinds.contains(where: \.fromOSM) else { return }
            do {
                let places = try await OSM.places(around: here, radius: radius).filter { kinds.contains($0.kind) }
                found += places
            } catch { osmProblem = "OpenStreetMap could not be reached, so peaks, waterfalls and springs may be missing."; osmError = "\(error)" }
        }
        for s in searches { await s.value }

        var shown: [Gem] = []
        func add(_ c: Candidate, _ shot: Shot, upTo limit: Int) {
            guard let show, shown.count < limit, !shown.contains(where: { Self.repeats($0, c, shot) }) else { return }
            var c = c; c.photo = shot.quality
            shown.append(Gem(candidate: c, area: items[c.id]?.addressRepresentations?.cityName, shot: shot))
            show(shown)
        }
        /// Looks for photos six places at a time, showing each place when its real photo is there.
        func photos(_ places: [Candidate], upTo limit: Int) async {
            for batch in stride(from: 0, to: places.count, by: 6).map({ Array(places[$0..<min($0 + 6, places.count)]) }) {
                let jobs = batch.map { c in
                    Task { @MainActor in
                        if let shot = await self.shot(for: c), shot.source != .terrain { add(c, shot, upTo: limit) }
                    }
                }
                for j in jobs { await j.value }
            }
        }
        // The public OpenStreetMap server can take a minute when it is busy: start with what Apple Maps found,
        // and leave two spots for the peaks and viewpoints that only OpenStreetMap knows.
        if show != nil {
            let early = Hidden.rank(found, radius: radius, count: count * 2)
            await photos(early, upTo: count - 2)
            for c in early { if let shot = shots[c.id] ?? nil { add(c, shot, upTo: 3) } }
        }
        await openStreetMap.value

        foundCount = found.count
        // The photo is the product: look for photos for the likely ones, then drop places without one.
        var likely = Hidden.rank(found, radius: radius, count: count * 2)
        await photos(likely.filter { c in !shown.contains { Hidden.same($0.candidate, c) } }, upTo: count)
        likely = likely.compactMap { c in
            guard let s = shots[c.id] ?? nil else { return nil }
            var c = c; c.photo = s.quality; return c
        }
        // The same photo never shows twice in one list.
        var pages = Set<URL>()
        var gems = Hidden.rank(likely, radius: radius, count: count * 2).compactMap { c -> Gem? in
            let shot = shots[c.id] ?? nil
            if let page = shot?.page { guard pages.insert(page).inserted else { return nil } }
            return Gem(candidate: c, area: items[c.id]?.addressRepresentations?.cityName, shot: shot)
        }.prefix(count).map { $0 }
        if show != nil {
            // What is on screen stays where it is, now with the height and fame OpenStreetMap knows; the rest follows.
            for i in shown.indices {
                guard let twin = Hidden.unique(found).first(where: { Hidden.same($0, shown[i].candidate) }) else { continue }
                shown[i].candidate.ele = twin.ele; shown[i].candidate.famous = twin.famous; shown[i].candidate.osm = twin.osm
            }
            let more = gems.filter { g in !shown.contains { Self.repeats($0, g.candidate, g.shot) } }
            gems = Array((shown + more).prefix(count))
        }
        // Places from OpenStreetMap carry no town: ask Apple Maps where they are.
        for i in gems.indices where gems[i].area == nil {
            guard let request = MKReverseGeocodingRequest(location: CLLocation(latitude: gems[i].candidate.latitude, longitude: gems[i].candidate.longitude)),
                  let item = try? await request.mapItems.first else { continue }
            gems[i].area = item.addressRepresentations?.cityWithContext ?? item.addressRepresentations?.regionName
        }
        return gems
    }

    /// Whether a place, or its photo, is already in the list as this gem.
    static func repeats(_ gem: Gem, _ c: Candidate, _ shot: Shot?) -> Bool {
        Hidden.same(gem.candidate, c) || (shot?.page != nil && gem.shot?.page == shot?.page)
    }

    private func search(_ kind: Kind, around here: CLLocation, radius: Double) async -> [MKMapItem] {
        if let categories = kind.categories {
            // Apple caps a points-of-interest circle at MKLocalPointsOfInterestRequest.maxRadius (2 km).
            // Wider asks search by words over the whole region, still limited to this kind's categories.
            if radius <= MKLocalPointsOfInterestRequest.maxRadius {
                let request = MKLocalPointsOfInterestRequest(center: here.coordinate, radius: radius)
                request.pointOfInterestFilter = MKPointOfInterestFilter(including: categories)
                do { return try await MKLocalSearch(request: request).start().mapItems }
                catch { searchErrors.append("\(kind.rawValue): \(error.localizedDescription)"); return [] }
            }
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = kind.title
            request.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: radius * 2, longitudinalMeters: radius * 2)
            request.resultTypes = .pointOfInterest
            request.pointOfInterestFilter = MKPointOfInterestFilter(including: categories)
            do { return try await MKLocalSearch(request: request).start().mapItems }
            catch { searchErrors.append("\(kind.rawValue): \(error.localizedDescription)"); return [] }
        }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = kind.words
        request.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: radius * 2, longitudinalMeters: radius * 2)
        request.resultTypes = .pointOfInterest
        return (try? await MKLocalSearch(request: request).start().mapItems) ?? []
    }

    /// The best photo of a place, kept on this phone: Wikimedia Commons first, Apple Look Around as the fallback, else none.
    func shot(for c: Candidate) async -> Shot? {
        if let known = shots[c.id] { return known }
        let key = c.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
        let meta = Photos.folder.appending(path: key + ".json")
        if let date = (try? meta.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
           Date.now.timeIntervalSince(date) < 14 * 86_400, let data = try? Data(contentsOf: meta), let s = try? JSONDecoder().decode(Shot.self, from: data) {
            shots[c.id] = s
            return s
        }
        // A curated hero first, then a Commons photo that passes the measured checks, then never a weak photo:
        // outdoors the real place in 3D terrain, in town (cafés and shops) the street from Look Around.
        var shot: Shot?
        #if DEBUG
        let terrainOnly = ProcessInfo.processInfo.arguments.contains("-terrain")   // debug: show the 3D fallback
        #else
        let terrainOnly = false
        #endif
        if !terrainOnly { shot = await curated(c, key: key) }
        if shot == nil, !terrainOnly { shot = await commons(c, key: key) }
        if shot == nil { shot = Kind.outdoors.contains(c.kind) ? await terrain(c, key: key) : await lookAround(c, key: key) }
        try? FileManager.default.createDirectory(at: Photos.folder, withIntermediateDirectories: true)
        // Only a photo is kept: "none" may just mean the network was away, and must not hide the place for two weeks.
        guard let shot else { return nil }
        try? JSONEncoder().encode(shot).write(to: meta, options: .atomic)
        shots[c.id] = shot
        return shot
    }

    private func commons(_ c: Candidate, key: String) async -> Shot? {
        var request = URLRequest(url: Photos.commonsURL(lat: c.latitude, lon: c.longitude, radius: c.kind.photoRadius), timeoutInterval: 20)
        request.setValue("Cursive-prototype/0.1 (iOS app)", forHTTPHeaderField: "User-Agent")
        let reply: (Data, URLResponse)
        do { reply = try await URLSession.shared.data(for: request) } catch { photoLog.append("\(c.name): commons \(error.localizedDescription)"); return nil }
        guard let images = try? Photos.parseCommons(reply.0) else {
            photoLog.append("\(c.name): commons unreadable \(String(decoding: reply.0.prefix(150), as: UTF8.self))"); return nil
        }
        photoLog.append("\(c.name): commons \(images.count) images, \(Photos.rank(images).count) usable")
        // Of the three best pictures of this place, keep the sharpest.
        var best: (CommonsImage, Data, CGImage, Double)?
        defer { photoLog.append("\(c.name): chose \(best?.0.title ?? "none")") }
        for image in Photos.choices(images, place: c.name).prefix(4) {
            var r = URLRequest(url: image.thumb ?? image.url, timeoutInterval: 30)
            r.setValue("Cursive-prototype/0.1 (iOS app)", forHTTPHeaderField: "User-Agent")
            guard let (bytes, _) = try? await URLSession.shared.data(for: r), let cg = Photos.image(bytes) else { continue }
            let p = Photos.pixels(cg, side: 256)
            let looks = Photos.looks(p)
            photoLog.append("  \(image.title.prefix(48)): contrast \(String(format: "%.2f", looks.contrast)) colour \(String(format: "%.2f", looks.saturation)) top \(String(format: "%.2f", looks.calmTop))")
            guard Photos.passes(looks) else { continue }
            let sharp = Photos.sharpness(grey: p.grey, width: p.width, height: p.height)
            let total = image.score! + min(1, sharp * 200)
            if best == nil || total > best!.3 { best = (image, bytes, cg, total) }
        }
        guard let (image, bytes, cg, _) = best else { return nil }
        return save(bytes, cg, key: key, source: .commons, credit: image.credit, page: image.page,
                    quality: image.featured ? 1 : image.quality ? 0.85 : 0.65)
    }

    private func curated(_ c: Candidate, key: String) async -> Shot? {
        guard let hero = Curated.hero(name: c.name, lat: c.latitude, lon: c.longitude) else { return nil }
        var r = URLRequest(url: Curated.url(hero.file), timeoutInterval: 20)
        r.setValue("Cursive-prototype/0.1 (iOS app)", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: r), let image = try? Photos.parseCommons(data).first else { return nil }
        var t = URLRequest(url: image.thumb ?? image.url, timeoutInterval: 30)
        t.setValue("Cursive-prototype/0.1 (iOS app)", forHTTPHeaderField: "User-Agent")
        guard let (bytes, _) = try? await URLSession.shared.data(for: t), let cg = Photos.image(bytes) else { return nil }
        photoLog.append("\(c.name): curated \(hero.file)")
        return save(bytes, cg, key: key, source: .commons, credit: image.credit, page: image.page, quality: 1)
    }

    /// The real place as Cursive's own 3D relief model (no satellite imagery), rendered to a still.
    private func terrain(_ c: Candidate, key: String) async -> Shot? {
        let at = CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude)
        guard let grid = try? await Relief.grid(around: at) else { photoLog.append("\(c.name): terrain failed"); return nil }
        guard let image = try? await TerrainModel(grid: grid, summit: at).image(size: CGSize(width: 600, height: 750)) else { return nil }
        guard let bytes = image.jpegData(compressionQuality: 0.9), let cg = image.cgImage else { return nil }
        photoLog.append("\(c.name): terrain")
        return save(bytes, cg, key: key, source: .terrain, credit: Relief.credit, page: nil, quality: 0.7)
    }

    private func lookAround(_ c: Candidate, key: String) async -> Shot? {
        let request = items[c.id].map { MKLookAroundSceneRequest(mapItem: $0) } ?? MKLookAroundSceneRequest(coordinate: .init(latitude: c.latitude, longitude: c.longitude))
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

    /// Opens Apple Maps with directions to the gem.
    func directions(to gem: Gem) {
        let item = items[gem.id] ?? {
            let i = MKMapItem(location: CLLocation(latitude: gem.candidate.latitude, longitude: gem.candidate.longitude), address: nil)
            i.name = gem.name
            return i
        }()
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
    }
}

/// Where the phone is, once.
@MainActor enum Here {
    static let manager = CLLocationManager()
    static func now() async -> CLLocation? {
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        do {
            for try await update in CLLocationUpdate.liveUpdates() {
                if let location = update.location { return location }
                if update.authorizationDenied || update.authorizationRestricted { return nil }
            }
        } catch {}
        return nil
    }
}
