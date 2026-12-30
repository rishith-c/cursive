import CoreLocation
import CryptoKit
import Foundation
import ImageIO
import os
import UIKit
import Vision

/// Home's places: the best ones near the person, chosen by `Near`, and the last ones kept to be drawn at once.
enum Feed {
    /// `cards`: the best, the nearest by road first. `rows`: what else there is, for the map.
    struct Found: Equatable {
        var cards: [Gem], rows: [Gem]
        /// It had to look this far, since there is too little within the drive that was asked for.
        var widened: Radius? = nil
    }
    @MainActor static func find(_ here: CLLocation, from: CLLocation? = nil, within: Radius = .chosen, api: PlacesAPI, maps: Bool = true, roads: Roads = .shared) async throws -> Found {
        // The kinds somebody turned off make room for others.
        let off = Filters.off()
        let c = try await Near.choose(around: here, from: from, within: within, only: off.isEmpty ? nil : Set(Kind.allCases).subtracting(off), api: api, maps: maps, roads: roads)
        return Found(cards: c.best, rows: c.rest, widened: c.widened)
    }

    /// Outdoors with a wide view: what a morning is watched from.
    static let wide: Set<Kind> = [.peak, .view, .volcano, .lighthouse, .beach, .arch, .waterfall, .canyon]

    /// A bar, a terrace or a private room, even when the map calls it a view: never a card.
    static func indoors(_ name: String) -> Bool {
        let n = " " + name.lowercased() + " "
        return [" bar ", " bar,", " lounge", " terrace", " room ", " restaurant", " hotel", " club ", " suite", " rooftop", " cafe", " café", " observation deck", " skydeck", " top of the mark "].contains { n.contains($0) }
    }

    static func gem(_ r: PlaceRow) -> Gem { Gem(candidate: Candidate(r), area: nil, shot: Photos.cached(Candidate(r))) }

    /// A town park or garden is not a gem: it never leads while any other kind is there (5A7).
    static func lead(_ cards: [Gem]) -> [Gem] {
        guard let first = cards.first, [.park, .garden, .place].contains(first.kind),
              let i = cards.firstIndex(where: { ![.park, .garden, .place].contains($0.kind) }) else { return cards }
        var c = cards; c.insert(c.remove(at: i), at: 0); return c
    }

    /// Fresh places in their order, each with the photo and the town it already had on screen.
    static func merge(shown: [Gem], fresh: [Gem]) -> [Gem] {
        fresh.map { f in
            guard let s = shown.first(where: { $0.id == f.id }) else { return f }
            var f = f; f.shot = f.shot ?? s.shot; f.area = f.area ?? s.area; return f
        }
    }

    // MARK: The last good feed, drawn at once next time

    struct Saved: Codable {
        var cards: [Gem], rows: [Gem], city: String?
        /// Where the places are looked for.
        var lat: Double, lon: Double
        /// The phone stood there. False or nil: a town or an address somebody chose, or not known.
        var stood: Bool?
        /// The drive they were chosen for, in minutes.
        var within: Int?
        var widened: Radius?
    }
    static let file = URL.applicationSupportDirectory.appending(path: "feed.json")
    static func load() -> Saved? { (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } }
    static func save(_ s: Saved) {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(s).write(to: file, options: .atomic)
    }
    /// A saved feed far from here is someone else's town: it is replaced, not merged.
    static func sameTown(_ s: Saved, _ here: CLLocation) -> Bool { here.distance(from: CLLocation(latitude: s.lat, longitude: s.lon)) < 30_000 }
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
