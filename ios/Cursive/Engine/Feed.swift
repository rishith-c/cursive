import CoreLocation
import CryptoKit
import Foundation
import ImageIO
import os
import UIKit
import Vision

/// Discover's places, from our own database (docs/brief-v1.md 5A2, 5A6, 5A7).
enum Feed {
    /// Photo places within 150 km, hidden ones first; then within 400 km; then the best without a photo.
    static let near = 150.0, far = 400.0
    /// Enough photo cards that the second step is not needed.
    static let enough = 8

    struct Found: Equatable { var cards: [Gem]; var rows: [Gem] }

    /// Near places without a photo come before far ones only when they are worth seeing.
    static let worth = 0.6

    /// The ladder: near photo places (hidden first), then near places worth seeing without a photo, then far photo
    /// places, a weekend trip away. The first two asks go together; the far one only when the near ones are short.
    static func find(_ here: CLLocation, api: PlacesAPI, maps: Bool = true) async throws -> Found {
        func ask(_ km: Double, photo: Bool) async throws -> [PlaceRow] {
            try await api.search(.init(near_lat: here.coordinate.latitude, near_lon: here.coordinate.longitude, radius_km: km,
                                       hidden_first: true, photo_only: photo, lim: 30))
        }
        async let pictured = ask(near, photo: true)
        async let any = ask(near, photo: false)
        // Who gets up for the clouds is asked for a summit too: the photo places may hold none, or only a low one.
        let liked = Taste.chosen
        async let summits = liked.contains(.clouds) ? try? api.search(.init(near_lat: here.coordinate.latitude, near_lon: here.coordinate.longitude, radius_km: Taste.hour / 1_000,
                                                                           kinds: Kind.peak.server + Kind.volcano.server, hidden_first: false, photo_only: true, lim: 30)) : nil
        let t0 = Date.now, log = Logger(subsystem: "app.cursive.prototype", category: "feed")
        // Outside the United States our own list has nothing, or only what lies across the border: Apple's maps, with free photos.
        async let out = maps ? Abroad.foreign(here) : false
        func abroad(_ ours: [Gem]) async -> Found? {
            guard maps else { return nil }
            let all = await Abroad.places(around: here, radius: 60_000, kinds: Abroad.wide + [.trail, .park], count: 24)
            guard !all.isEmpty else { return nil }
            return Taste.lead(split(all.filter { $0.candidate.photoFile != nil }, [], await Abroad.others(ours, than: all), all.filter { $0.candidate.photoFile == nil }), liked: liked)
        }
        let photos: [PlaceRow]
        do { photos = try await pictured }
        catch {
            if error as? PlacesError != .offline, await out, let found = await abroad([]) { return found }
            throw error
        }
        log.debug("find near photos \(photos.count) \(Date.now.timeIntervalSince(t0), format: .fixed(precision: 2)) s")
        var plain = ((try? await any) ?? []).filter { $0.photo_file == nil }
        log.debug("find near any \(Date.now.timeIntervalSince(t0), format: .fixed(precision: 2)) s")
        let good = plain.filter { ($0.quality ?? 0) >= worth }
        var farPhotos: [PlaceRow] = []
        if photos.count + good.count < enough {
            farPhotos = ((try? await ask(far, photo: true)) ?? []).filter { r in !photos.contains { $0.id == r.id } }
            log.debug("find far photos \(farPhotos.count) \(Date.now.timeIntervalSince(t0), format: .fixed(precision: 2)) s")
        }
        let foreign = await out
        if foreign || photos.isEmpty && good.isEmpty && farPhotos.isEmpty && plain.isEmpty, let found = await abroad((photos + farPhotos).map(gem)) { return found }
        if photos.isEmpty, good.isEmpty, farPhotos.isEmpty, plain.isEmpty { plain = ((try? await ask(far, photo: false)) ?? []).filter { $0.photo_file == nil } }
        var found = split(photos.map(gem), good.map(gem), farPhotos.map(gem), plain.map(gem))
        found.cards = order(found.cards, here: here)
        found = Taste.lead(found, liked: liked)
        if let top = await summit(summits ?? []) { found.cards = [top] + found.cards.filter { $0.id != top.id }; found.rows.removeAll { $0.id == top.id } }
        return found
    }

    /// The summit to stand on above the clouds: worth seeing, near, and high, though past 900 m more height counts for
    /// nothing: it only finds harder climbs. Checked for eleven cities (2026-12-24): Mount Tamalpais, Green Mountain,
    /// Camelback, Ensign Peak, East Tiger.
    static func summit(_ rows: [PlaceRow]) -> Gem? {
        func worth(_ r: PlaceRow) -> Double { min(900, r.ele_m ?? 0) * (r.quality ?? 0) / (1 + (r.distance_km ?? 0) / 40) }
        let easy = rows.filter { r in (r.ele_m ?? 0) <= Taste.alpine && worth(r) > 0 && !indoors(r.name) }
        return easy.max { worth($0) < worth($1) }.map(gem)
    }

    /// Outdoors with a wide view: the lead and the second card are these when any is there (coordinator, 2026-12-21:
    /// bushes on Jayne's Hill, a dark creek in Chicago and a hotel bar led).
    static let wide: Set<Kind> = [.peak, .view, .volcano, .lighthouse, .beach, .arch, .waterfall, .canyon]

    /// A bar, a terrace or a private room, even when the map calls it a view: never a card.
    static func indoors(_ name: String) -> Bool {
        let n = " " + name.lowercased() + " "
        return [" bar ", " bar,", " lounge", " terrace", " room ", " restaurant", " hotel", " club ", " suite", " rooftop", " cafe", " café", " observation deck", " skydeck", " top of the mark "].contains { n.contains($0) }
    }

    /// Discover's order: the places chosen by eye for this area first (picks.json), then two wide views, then the rest.
    static func order(_ cards: [Gem], here: CLLocation) -> [Gem] {
        var rest = lead(cards.filter { !indoors($0.name) }), top: [Gem] = []
        for id in Picks.ids(near: here) { if let i = rest.firstIndex(where: { $0.id == id }) { top.append(rest.remove(at: i)) } }
        while top.count < 2, let i = rest.firstIndex(where: { wide.contains($0.kind) }) { top.append(rest.remove(at: i)) }
        return top + rest
    }

    static func gem(_ r: PlaceRow) -> Gem { Gem(candidate: Candidate(r), area: nil, shot: Photos.cached(Candidate(r))) }

    /// Cards in that order; with none of those, the best places without a photo become cards that show their land.
    static func split(_ photos: [Gem], _ good: [Gem], _ far: [Gem], _ plain: [Gem]) -> Found {
        var cards = Array((photos + good + far).prefix(12))
        if cards.isEmpty { cards = Array(plain.prefix(6)) }
        let rows = plain.filter { p in !cards.contains { $0.id == p.id } }
        return Found(cards: lead(cards), rows: Array(rows.prefix(8)))
    }

    /// A town park or garden is not a gem: it never leads while any other kind is there (5A7).
    static func lead(_ cards: [Gem]) -> [Gem] {
        guard let first = cards.first, [.park, .garden, .place].contains(first.kind),
              let i = cards.firstIndex(where: { ![.park, .garden, .place].contains($0.kind) }) else { return cards }
        var c = cards; c.insert(c.remove(at: i), at: 0); return c
    }

    /// The cards as wide as the page, in Discover's rhythm: today's gem, then the first of every six.
    static func large(_ i: Int) -> Bool { i == 0 || (i - 1) % 6 == 0 }

    /// Fresh places after a saved feed: what is on screen stays where it is, new places come in below (5A6).
    static func merge(shown: [Gem], fresh: [Gem]) -> [Gem] {
        let kept = shown.compactMap { s in fresh.first { $0.id == s.id }.map { f in var f = f; f.shot = f.shot ?? s.shot; f.area = f.area ?? s.area; return f } }
        return kept + fresh.filter { f in !kept.contains { $0.id == f.id } }
    }

    // MARK: The last good feed, drawn at once next time

    struct Saved: Codable { var cards: [Gem]; var rows: [Gem]; var city: String?; var lat: Double; var lon: Double }
    static let file = URL.applicationSupportDirectory.appending(path: "feed.json")
    static func load() -> Saved? { (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } }
    static func save(_ s: Saved) {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(s).write(to: file, options: .atomic)
    }
    /// A saved feed far from here is someone else's town: it is replaced, not merged.
    static func sameTown(_ s: Saved, _ here: CLLocation) -> Bool { here.distance(from: CLLocation(latitude: s.lat, longitude: s.lon)) < 30_000 }
}

/// Places chosen by eye for an area, in order, used before any ranking (Resources/picks.json, ids from our database).
enum Picks {
    struct Area: Decodable, Sendable { var area: String; var lat: Double; var lon: Double; var km: Double; var ids: [String] }
    static let areas: [Area] = Bundle.main.url(forResource: "picks", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([Area].self, from: $0) } ?? []
    /// The nearest area that holds this point; none, none.
    static func ids(near here: CLLocation, in areas: [Area] = areas) -> [String] {
        func d(_ a: Area) -> Double { here.distance(from: CLLocation(latitude: a.lat, longitude: a.lon)) }
        return areas.filter { d($0) <= $0.km * 1_000 }.min { d($0) < d($1) }?.ids ?? []
    }
}

extension Photos {
    /// Commons' own thumbnail widths, which it keeps made.
    static let widths = [330, 500, 960, 1280, 1920]
    /// The smallest kept width that fills `points` on this screen.
    static func width(for points: CGFloat, scale: CGFloat) -> Int { widths.first { CGFloat($0) >= points * scale * 0.85 } ?? widths.last! }
    /// The width that fills a frame, by the photo's own shape: a wide photo in a tall frame is drawn wider than the frame.
    /// The shape is read from the copy already here; without one, 3 to 2.
    static func width(filling size: CGSize, scale: CGFloat, shot: Shot?) -> Int {
        var aspect: CGFloat = 1.5
        if let shot, let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: widest(shot).path) as CFURL, nil),
           let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
           let w = p[kCGImagePropertyPixelWidth] as? CGFloat, let h = p[kCGImagePropertyPixelHeight] as? CGFloat, h > 0 { aspect = w / h }
        return width(for: max(size.width, size.height * aspect), scale: scale)
    }

    /// A Commons file's thumbnail at a width, by the file name alone.
    static func thumb(_ file: String, width: Int) -> URL {
        let name = file.replacingOccurrences(of: " ", with: "_")
        let hash = Insecure.MD5.hash(data: Data(name.utf8)).map { String(format: "%02x", $0) }.joined()
        let enc = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_.()~,!*'")))!
        let ext = (name as NSString).pathExtension.lowercased(), suffix = ["svg", "tif", "tiff"].contains(ext) ? ".png" : ""
        return URL(string: "https://upload.wikimedia.org/wikipedia/commons/thumb/\(hash.prefix(1))/\(hash.prefix(2))/\(enc)/\(width)px-\(enc)\(suffix)")!
    }
    /// When the original is narrower than the width asked, Commons sends the original this way.
    static func filePath(_ file: String, width: Int) -> URL {
        URL(string: "https://commons.wikimedia.org/wiki/Special:FilePath/\(file.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_.()")))!)?width=\(width)")!
    }
    static func key(_ file: String) -> String { "db-" + Insecure.MD5.hash(data: Data(file.utf8)).map { String(format: "%02x", $0) }.joined().prefix(16) }

    /// The photo already kept on this phone for a place: the sharp one, else its tiny copy.
    static func cached(_ c: Candidate) -> Shot? {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-fresh") { return nil }
        #endif
        guard let file = c.photoFile else { return nil }
        let k = key(file)
        if let data = try? Data(contentsOf: folder.appending(path: k + ".json")), let shot = try? JSONDecoder().decode(Shot.self, from: data),
           FileManager.default.fileExists(atPath: shot.path) { return shot }
        return FileManager.default.fileExists(atPath: folder.appending(path: k + first).path) ? provisional(c, k) : nil
    }

    private static func credit(_ c: Candidate) -> String { "Photo: " + [c.photoAuthor, c.photoLicense].compactMap { $0 }.joined(separator: ", ") + ", Wikimedia Commons" }
    private static func page(_ file: String) -> URL? {
        URL(string: "https://commons.wikimedia.org/wiki/File:" + file.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)!)
    }
    private static func provisional(_ c: Candidate, _ k: String) -> Shot {
        var s = Shot(file: k + first, source: .commons, credit: credit(c), page: page(c.photoFile!), colours: [], quality: c.photo)
        s.tiny = s.file
        return s
    }

    /// Commons asks for two downloads at a time at most (`Line`) and answers a burst with 429. One download at a time per picture,
    /// shared by every view that wants it; three tries a run; and after a refusal nothing is asked for as long as Commons
    /// says, or ten minutes. Behind a lock: many downloads read and write it at once.
    struct Gate {
        var tries: [String: Int] = [:]
        var running: [String: Task<CGImage?, Never>] = [:]
        var until = Date.distantPast
        /// Whether a picture may be asked for now. Counts the try.
        mutating func ask(_ name: String, at now: Date = .now) -> Bool {
            guard now >= until, tries[name, default: 0] < 3 else { return false }
            tries[name, default: 0] += 1
            return true
        }
        /// Commons said to wait: `after` is its Retry-After, in seconds. The refused try does not count.
        mutating func refused(_ name: String, after: Double?, at now: Date = .now) {
            until = max(until, now.addingTimeInterval(min(86_400, max(1, after ?? 600))))
            tries[name, default: 1] -= 1
        }
        /// Nobody answered, as on a trail without signal: that try does not count either.
        mutating func unheard(_ name: String) { tries[name, default: 1] -= 1 }
    }
    private static let gate = OSAllocatedUnfairLock(initialState: Gate())
    static var paused: Bool { gate.withLock { $0.until > .now } }

    /// Two downloads at a time for the whole app; what is on screen now goes before what waits below it.
    actor Line {
        private var free: Int
        private var waiting: [(ahead: Bool, go: CheckedContinuation<Void, Never>)] = []
        init(_ places: Int = 2) { free = places }
        func enter(ahead: Bool) async {
            if free > 0 { free -= 1; return }
            await withCheckedContinuation { waiting.append((ahead, $0)) }
        }
        func leave() {
            guard !waiting.isEmpty else { free += 1; return }
            waiting.remove(at: waiting.firstIndex { $0.ahead } ?? 0).go.resume()
        }
    }
    private static let line = Line()

    /// A picture already on this phone: its name says the photo and the width, so it never changes.
    private static func onPhone(_ name: String) -> CGImage? {
        #if DEBUG
        if !Set(["-fresh", "-photo"]).isDisjoint(with: ProcessInfo.processInfo.arguments) { return nil }
        #endif
        return (try? Data(contentsOf: folder.appending(path: name))).flatMap(image)
    }

    private static func download(_ file: String, width: Int, to name: String, ahead: Bool) async -> CGImage? {
        // Its own task: a view that goes away does not stop the photo others wait for.
        let job = gate.withLock { g -> Task<CGImage?, Never> in
            if let running = g.running[name] { return running }
            let t = Task.detached(priority: .userInitiated) {
                func take() async -> CGImage? {
                    await line.enter(ahead: ahead)
                    let cg = await get(file, width: width, to: name)
                    await line.leave()
                    return cg
                }
                var cg = onPhone(name)
                if cg == nil { cg = await take() }
                // A dropped connection is common outdoors, and Commons often says to wait only seconds: once more then.
                if cg == nil {
                    let wait = gate.withLock { $0.until.timeIntervalSinceNow }
                    if wait <= 30 { try? await Task.sleep(for: .seconds(max(2, wait + 0.5))); cg = await take() }
                }
                gate.withLock { $0.running[name] = nil }
                return cg
            }
            g.running[name] = t
            return t
        }
        return await job.value
    }

    private static func get(_ file: String, width: Int, to name: String) async -> CGImage? {
        guard gate.withLock({ $0.ask(name) }) else { return nil }
        #if DEBUG
        // -photo slow: every photo waits (small 3 s, sharp 11 s), as on a slow network; -photo never: the sharp one never comes.
        let a = ProcessInfo.processInfo.arguments, mode = a.firstIndex(of: "-photo").flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil }
        if mode == "slow" { try? await Task.sleep(for: .seconds(width > small ? 11 : 3)) }
        if mode == "never", width > small { try? await Task.sleep(for: .seconds(3600)); return nil }
        #endif
        for url in [thumb(file, width: width), filePath(file, width: width)] {
            var r = URLRequest(url: url, timeoutInterval: 15)
            r.setValue("Cursive/1.0 (iOS app)", forHTTPHeaderField: "User-Agent")
            // No answer at all: the other address would wait as long.
            guard let (bytes, response) = try? await URLSession.shared.data(for: r) else { gate.withLock { $0.unheard(name) }; return nil }
            let http = response as? HTTPURLResponse
            if http?.statusCode == 429 {
                gate.withLock { $0.refused(name, after: http?.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init)) }
                return nil
            }
            guard http?.statusCode == 200, let cg = image(bytes) else { continue }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            guard (try? bytes.write(to: folder.appending(path: name), options: .atomic)) != nil else { return nil }
            return cg
        }
        return nil
    }

    /// The width of the copy that comes first, one Commons keeps made: about 25 KB, and clear enough to look at. (120 px,
    /// used before, showed as blocks on a card.)
    static let small = 330
    private static let first = "-first.jpg"

    /// A picture's name without its width: "db-1a2b-330.jpg" and "db-1a2b-1280.jpg" are one photo.
    static func base(_ file: String) -> String {
        guard file.hasPrefix("db-"), let dash = file.lastIndex(of: "-"), dash > file.index(file.startIndex, offsetBy: 3) else { return file }
        return String(file[..<dash])
    }
    /// The same photo at the greatest width on this phone: a small row's copy is never stretched over a large card.
    static func widest(_ shot: Shot) -> Shot {
        #if DEBUG
        // -photo plays a slow network: a sharp copy from an earlier run would hide it.
        if ProcessInfo.processInfo.arguments.contains("-photo") { return shot }
        #endif
        return widest(shot, in: folder)
    }
    static func widest(_ shot: Shot, in folder: URL) -> Shot {
        let b = base(shot.file)
        guard b != shot.file, let w = widths.last(where: { $0 > (shot.waiting ? 0 : shot.width ?? 0) && FileManager.default.fileExists(atPath: folder.appending(path: "\(b)-\($0).jpg").path) }) else { return shot }
        var s = shot
        s.file = "\(b)-\(w).jpg"; s.width = w
        return s
    }

    /// The small copy first (A25), kept.
    static func fetchTiny(_ c: Candidate) async -> Shot? {
        guard let file = c.photoFile else { return nil }
        if let s = cached(c) { return s }
        let k = key(file)
        guard await download(file, width: small, to: k + first, ahead: true) != nil else { return nil }
        return provisional(c, k)
    }

    /// The place's own photo from our database, fetched at `width` and kept, with its author and licence.
    /// `ahead`: it is on screen now, so it does not wait behind the feed's other photos.
    static func fetch(_ c: Candidate, width: Int, ahead: Bool = false) async -> Shot? {
        guard let file = c.photoFile else { return nil }
        if let s = cached(c), !s.waiting, let w = s.width, w >= width { return s }
        let k = key(file), name = "\(k)-\(width).jpg"
        guard let cg = await download(file, width: width, to: name, ahead: ahead) else { return nil }
        var shot = Shot(file: name, source: .commons, credit: credit(c), page: page(file), colours: palette(pixels(cg, side: 48).rgb).map(hex), quality: c.photo)
        shot.width = width; shot.tiny = k + first; shot.focus = await focus(cg)
        try? JSONEncoder().encode(shot).write(to: folder.appending(path: k + ".json"), options: .atomic)
        return shot
    }

    /// Vision waits on its own work, so it never runs on Swift's few shared threads: ten photos at once held every one of
    /// them on an iPhone 17 Pro, and the photos were on the phone but never shown (2026-12-25). One at a time on its own
    /// queue, and a photo waits two seconds for it at most; without an answer the crop is centred.
    private static let eyes = DispatchQueue(label: "photos.focus", qos: .userInitiated)
    static func focus(_ cg: CGImage) async -> [Double]? {
        await withCheckedContinuation { (c: CheckedContinuation<[Double]?, Never>) in
            let answered = OSAllocatedUnfairLock(initialState: false)
            @Sendable func answer(_ f: [Double]?) {
                guard answered.withLock({ done in defer { done = true }; return !done }) else { return }
                c.resume(returning: f)
            }
            eyes.async { if !answered.withLock({ $0 }) { answer(look(cg)) } }
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 2) { answer(nil) }
        }
    }

    /// Where the eye goes in a photo: the union of Vision's salient objects, as top and foot from the top.
    private static func look(_ cg: CGImage) -> [Double]? {
        let r = VNGenerateAttentionBasedSaliencyImageRequest()
        try? VNImageRequestHandler(cgImage: cg).perform([r])
        guard let boxes = r.results?.first?.salientObjects, !boxes.isEmpty else { return nil }
        let u = boxes.map(\.boundingBox).reduce(CGRect.null) { $0.union($1) }
        return [1 - u.maxY, 1 - u.minY]
    }

    nonisolated(unsafe) private static let tinies = NSCache<NSString, UIImage>()
    /// A shot's tiny copy, made from the sharp photo when there is none yet. Small enough to read on the first frame.
    static func tinyImage(_ shot: Shot) -> UIImage? {
        let name = shot.tiny ?? "small-" + shot.file.replacingOccurrences(of: "/", with: "_")
        if let hit = tinies.object(forKey: name as NSString) { return hit }
        let path = folder.appending(path: name).path
        if !FileManager.default.fileExists(atPath: path) {
            guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: shot.path) as CFURL, nil),
                  let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: small] as CFDictionary),
                  let data = UIImage(cgImage: cg).jpegData(compressionQuality: 0.7) else { return nil }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
        }
        guard let image = UIImage(contentsOfFile: path) else { return nil }
        tinies.setObject(image, forKey: name as NSString)
        return image
    }
}
