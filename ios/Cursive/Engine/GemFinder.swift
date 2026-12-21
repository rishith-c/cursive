import CoreLocation
import MapKit
import UIKit

/// A place worth going to, ready to show.
struct Gem: Identifiable, Hashable, Codable, Sendable {
    var candidate: Candidate
    var area: String?
    var shot: Shot?
    var id: String { candidate.id }
    var name: String { candidate.name }
    var kind: Kind { candidate.kind }
    var coordinate: CLLocationCoordinate2D { .init(latitude: candidate.latitude, longitude: candidate.longitude) }
    var distance: String { Gem.distance(candidate.metres) }
    /// A distance in miles or kilometres, never feet or metres: beside a height, "1,450 ft" read as one.
    static func distance(_ metres: Double) -> String {
        let miles = Locale.current.measurementSystem != .metric, far = metres / (miles ? 1_609.344 : 1_000)
        return Measurement(value: max(0.1, far), unit: miles ? UnitLength.miles : UnitLength.kilometers)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(far < 9.95 ? 0...1 : 0...0))))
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
    /// After a `pictured` search: the best eight places it left out for want of a photograph.
    private(set) var unpictured: [Gem] = []

    /// `pictured`: only places with a photograph of their own (Discover; the rest are in `unpictured`); otherwise a place without one is listed plain.
    func find(around here: CLLocation, radius: Double, kinds: [Kind], count: Int = 20, pictured: Bool = false) async -> [Gem] {
        var found: [Candidate] = []
        let searches = kinds.filter { $0.categories != nil || $0.words != nil }.map { kind in
            Task { @MainActor in
                for item in await self.search(kind, around: here, radius: radius) {
                    guard let name = item.name, Access.open(name, kind: kind, category: item.pointOfInterestCategory, host: item.url?.host()) else { continue }
                    let c = item.location.coordinate
                    let id = item.identifier?.rawValue ?? "\(name)@\(c.latitude),\(c.longitude)"
                    items[id] = item
                    found.append(Candidate(id: id, name: name, kind: kind, metres: item.location.distance(from: here), latitude: c.latitude, longitude: c.longitude))
                }
            }
        }
        osmProblem = nil
        if kinds.contains(where: \.fromOSM) {
            do { found += try await OSM.places(around: here, radius: radius).filter { kinds.contains($0.kind) } }
            catch { osmProblem = "OpenStreetMap could not be reached, so peaks, waterfalls and springs may be missing."; osmError = "\(error)" }
        }
        for s in searches { await s.value }

        foundCount = found.count
        // The photo is the product: look for photos for the likely ones, and rank places with a good one higher.
        var likely = Hidden.rank(found, radius: radius, count: count * (pictured ? 3 : 2))
        for batch in stride(from: 0, to: likely.count, by: 6).map({ Array(likely[$0..<min($0 + 6, likely.count)]) }) {
            let jobs = batch.map { c in Task { @MainActor in _ = await self.shot(for: c) } }
            for j in jobs { await j.value }
        }
        likely = likely.map { c in var c = c; c.photo = (shots[c.id] ?? nil)?.quality ?? 0; return c }
        if pictured {
            let bare = { (c: Candidate) in (self.shots[c.id] ?? nil).map { $0.source == .terrain } ?? true }
            unpictured = await placed(Hidden.rank(likely.filter(bare), radius: radius, count: 8).map { Gem(candidate: $0, area: items[$0.id]?.addressRepresentations?.cityName, shot: shots[$0.id] ?? nil) })
            likely.removeAll(where: bare)
        }
        // The same photo never shows twice in one list.
        var pages = Set<URL>()
        let gems = Hidden.rank(likely, radius: radius, count: count * 2).compactMap { c -> Gem? in
            let shot = shots[c.id] ?? nil
            if let page = shot?.page { guard pages.insert(page).inserted else { return nil } }
            return Gem(candidate: c, area: items[c.id]?.addressRepresentations?.cityName, shot: shot)
        }.prefix(count).map { $0 }
        return await placed(gems)
    }

    /// Places from OpenStreetMap carry no town: ask Apple Maps where they are.
    private func placed(_ list: [Gem]) async -> [Gem] {
        var gems = list
        for i in gems.indices where gems[i].area == nil {
            guard let request = MKReverseGeocodingRequest(location: CLLocation(latitude: gems[i].candidate.latitude, longitude: gems[i].candidate.longitude)),
                  let item = try? await request.mapItems.first else { continue }
            gems[i].area = item.addressRepresentations?.cityWithContext ?? item.addressRepresentations?.regionName
        }
        return gems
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
        // ".own": picked since a photo has to name its place; picks from before are made again.
        let meta = Photos.folder.appending(path: key + ".own.json")
        if let date = (try? meta.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
           Date.now.timeIntervalSince(date) < 14 * 86_400, let data = try? Data(contentsOf: meta) {
            let s = (try? JSONDecoder().decode(Shot?.self, from: data)) ?? nil
            // Reliefs from before the navy cards (no "-r2") are made again.
            if s?.source != .terrain || s?.file.hasSuffix("-r2.jpg") == true {
                shots[c.id] = s
                return s
            }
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
        try? JSONEncoder().encode(shot).write(to: meta, options: .atomic)
        shots[c.id] = shot
        return shot
    }

    private func commons(_ c: Candidate, key: String) async -> Shot? {
        var request = URLRequest(url: Photos.commonsURL(c.name, lat: c.latitude, lon: c.longitude, radius: c.kind.photoRadius), timeoutInterval: 20)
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

    /// The real place as Cursive's own 3D relief model (no satellite imagery), rendered to a still in the navy set.
    /// Flat ground (a beach, a city park) makes a relief that does not read: then no picture.
    private func terrain(_ c: Candidate, key: String) async -> Shot? {
        let at = CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude)
        if let grid = try? await Relief.grid(around: at), let model = try? await TerrainModel(grid: grid, summit: at, skin: .navy) {
            model.frameForCard()
            if let image = try? await model.image(size: CGSize(width: 600, height: 750)), let bytes = image.jpegData(compressionQuality: 0.9),
               let cg = image.cgImage, Self.reads(cg) {
                photoLog.append("\(c.name): terrain")
                return save(bytes, cg, key: key + "-r2", source: .terrain, credit: Relief.credit, page: nil, quality: 0.7)
            }
        }
        photoLog.append("\(c.name): terrain does not read, no picture")
        return nil
    }

    /// Whether a relief has enough light and shade to read as a picture: the spread of its luminance.
    nonisolated static func reads(_ cg: CGImage) -> Bool {
        let l = Frost.pixels(cg).map(Frost.luminance)
        guard !l.isEmpty else { return false }
        let mean = l.reduce(0, +) / Double(l.count)
        let sd = (l.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(l.count)).squareRoot()
        return sd > 0.05
    }

    /// Discover's header photo, fetched once and kept with its credit.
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
    /// The street address of a point, in Apple Maps' short form.
    static func address(_ l: CLLocation) async -> String? {
        guard let item = try? await MKReverseGeocodingRequest(location: l)?.mapItems.first else { return nil }
        return item.address?.shortAddress ?? item.address?.fullAddress ?? item.name
    }
}
