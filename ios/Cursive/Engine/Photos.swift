import CoreGraphics
import Foundation
import ImageIO

/// A photo chosen for a place, with its credit and its own colours.
struct Shot: Codable, Hashable, Sendable {
    enum Source: String, Codable, Sendable { case commons, lookAround, terrain, bundled }
    var file: String          // in the photo cache folder
    var source: Source
    var credit: String?       // "Photo: Jane Doe, CC BY-SA 4.0, Wikimedia Commons"
    var page: URL?            // the photo's page, for the credit link
    var colours: [String]     // 3 to 5 hex colours, most common first
    var quality: Double       // 0 to 1, used in ranking
    /// The width it was fetched at, for photos from our database.
    var width: Int? = nil
    /// Its tiny copy (about 40 px), shown softened until the sharp one is there (A25). When it is `file` itself, the
    /// sharp photo has not come yet.
    var tiny: String? = nil
    var waiting: Bool { tiny == file }
    /// The subject's top and foot, 0 to 1 from the photo's top (Vision's attention), so a card's crop keeps it clear of
    /// the frost.
    var focus: [Double]? = nil
    /// The Sky screen's own sky photos are in the app; every other photo is in the photo cache.
    var path: String { source == .bundled ? Bundle.main.path(forResource: file, ofType: nil) ?? "" : Photos.folder.appending(path: file).path }
    /// The credit as a page shows it; the link goes to the file on Commons.
    var shortCredit: String? { credit.map { $0.replacingOccurrences(of: ", Wikimedia Commons", with: "") } }
    /// This photo, unless it is one kept from when a place without a photo borrowed a nearby place's: then none.
    var own: Shot? { credit?.hasPrefix("Nearby:") == true ? nil : self }
    /// The photo a map pin may show: every photo here is of its own place (Photos.names), but one grey relief render
    /// looks like the next at 44 pt, so it is not a pin (nil: a plain pin).
    static func pin(_ shot: Shot?) -> Shot? { shot?.source == .commons || shot?.source == .lookAround ? shot : nil }
}

/// One image from Wikimedia Commons near a place.
struct CommonsImage: Equatable, Sendable {
    var title: String
    var url: URL, thumb: URL?, page: URL?
    var width, height: Int
    var mime: String
    var featured = false, quality = false
    var author: String?, licence: String?
    var categories: [String] = []

    var credit: String {
        "Photo: " + [author, licence].compactMap { $0 }.joined(separator: ", ") + (author == nil && licence == nil ? "" : ", ") + "Wikimedia Commons"
    }
    /// How good a hero photo this is likely to be, from what Commons says about it. nil means not usable.
    var score: Double? {
        let long = max(width, height), aspect = Double(width) / Double(max(1, height))
        let name = title.lowercased()
        let bad = ["map", "diagram", "logo", "plan", "sign", "plaque", "panorama", "chart", "drawing", "scan", "coat of arms", "flag"]
        guard mime == "image/jpeg", long >= 2000, (0.5...2.2).contains(aspect), !bad.contains(where: name.contains) else { return nil }
        return (featured ? 3 : 0) + (quality ? 2 : 0) + min(1.5, log2(Double(width * height) / 4_000_000) + 1) - abs(log2(aspect / 1.4)) * 0.5
    }
}

enum Photos {
    static let folder = URL.cachesDirectory.appending(path: "photos", directoryHint: .isDirectory)

    /// The Commons query for files taken within `radius` metres that mention the place's name.
    static func commonsURL(_ place: String, lat: Double, lon: Double, radius: Int) -> URL {
        let name = (wanted(place).last ?? []).joined(separator: " ")
        var c = URLComponents(string: "https://commons.wikimedia.org/w/api.php")!
        c.queryItems = [
            .init(name: "action", value: "query"), .init(name: "format", value: "json"), .init(name: "formatversion", value: "2"),
            .init(name: "generator", value: "search"), .init(name: "gsrsearch", value: "\"\(name)\" nearcoord:\(min(10_000, radius))m,\(lat),\(lon)"),
            .init(name: "gsrnamespace", value: "6"), .init(name: "gsrlimit", value: "40"),
            .init(name: "prop", value: "imageinfo|categories"), .init(name: "iiprop", value: "url|size|mime|extmetadata"),
            .init(name: "iiurlwidth", value: "1600"), .init(name: "iiextmetadatafilter", value: "Artist|LicenseShortName|Categories"),
            .init(name: "clcategories", value: "Category:Featured pictures on Wikimedia Commons|Category:Quality images|Category:Valued images sorted by promotion date"), .init(name: "cllimit", value: "max"),
        ]
        return c.url!
    }

    static func parseCommons(_ data: Data) throws -> [CommonsImage] {
        struct Reply: Decodable {
            struct Query: Decodable { var pages: [Page]? }
            struct Page: Decodable {
                var title: String
                var imageinfo: [Info]?
                var categories: [Cat]?
            }
            struct Cat: Decodable { var title: String }
            struct Info: Decodable {
                var url: URL, thumburl: URL?, descriptionurl: URL?
                var width, height: Int
                var mime: String
                var extmetadata: [String: Meta]?
            }
            struct Meta: Decodable { var value: String }
            var query: Query?
        }
        let plain = { (html: String?) -> String? in
            guard let html else { return nil }
            let text = html.replacing(/<[^>]+>/, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        }
        return try JSONDecoder().decode(Reply.self, from: data).query?.pages?.compactMap { p in
            guard let i = p.imageinfo?.first else { return nil }
            let cats = (p.categories ?? []).map(\.title)
            return CommonsImage(title: p.title, url: i.url, thumb: i.thumburl, page: i.descriptionurl, width: i.width, height: i.height, mime: i.mime,
                                featured: cats.contains { $0.contains("Featured") }, quality: cats.contains { $0.contains("Quality") },
                                author: plain(i.extmetadata?["Artist"]?.value), licence: plain(i.extmetadata?["LicenseShortName"]?.value),
                                categories: (i.extmetadata?["Categories"]?.value ?? "").split(separator: "|").map(String.init))
        } ?? []
    }

    /// Words of a place name that say which place it is ("Rodeo" in "Rodeo Beach"), not what kind.
    static func nameWords(_ name: String) -> Set<String> {
        let generic: Set<String> = ["park", "beach", "state", "point", "mount", "mountain", "peak", "the", "of", "and", "trail", "view", "vista",
                                    "lookout", "overlook", "falls", "lake", "cove", "hill", "east", "west", "north", "south", "san", "santa", "francisco", "area"]
        return Set(name.lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count >= 4 && !generic.contains($0) })
    }

    /// The usable images, best first.
    static func rank(_ images: [CommonsImage]) -> [CommonsImage] {
        images.filter { $0.score != nil }.sorted { $0.score! > $1.score! }
    }

    /// A file whose name says it shows people, an event, an animal, a plant, a vehicle or a street is not a picture of the place.
    static func offSubject(_ title: String) -> Bool {
        let t = title.lowercased()
        let words = Set(t.split { !$0.isLetter }.map(String.init))
        let stop: Set<String> = ["march", "protest", "rally", "parade", "festival", "concert", "game", "race", "regatta", "sailgp", "wedding",
            "portrait", "skater", "people", "crowd", "avenue", "street", "boulevard", "blvd", "building", "house", "basilica", "church",
            "museum", "station", "school", "airport", "parking", "construction", "reconstruction", "ship", "boat", "ss", "mv", "uss",
            "minidrone", "drone", "dog", "dogs", "pelican", "killdeer", "wagtail", "gull", "bird", "birds", "oyster", "oysters", "flower",
            "flowers", "oak", "willow", "gall", "sandbags", "windsock", "car", "bus", "train", "sign", "plaque", "interior", "statue",
            "aerial", "map", "poster", "night", "facility", "maintenance", "resort", "townhouses", "prop", "iss", "earth"]
        // "Killdeer at Rodeo Beach", "Carlos at Fort Funston": something photographed at the place, unless that something is scenery.
        if let m = t.firstMatch(of: #/^(?:file:)?(.+?) (?:at|ac|in|on) /#), !scenic(String(m.1)) { return true }
        // A Latin species name in brackets, "(Pelecanus occidentalis)", means a plant or animal.
        return !words.isDisjoint(with: stop) || title.contains(/\([A-Z][a-z]+ [a-z]+\)/)
    }

    /// Words that say a file shows scenery.
    static func scenic(_ title: String) -> Bool {
        let words = Set(title.lowercased().split { !$0.isLetter }.map(String.init))
        return !words.isDisjoint(with: ["beach", "coast", "view", "overlook", "sunset", "sunrise", "headlands", "cliff", "cliffs", "bay", "shore",
            "trail", "summit", "peak", "mount", "mountain", "falls", "waterfall", "lake", "ocean", "sea", "cove", "point", "vista", "hill", "hills",
            "ridge", "canyon", "creek", "river", "forest", "park", "spring", "springs", "lagoon", "dunes", "rocks", "fog", "panoramio"])
    }

    /// Whether a file's title or category names the place (docs/how-it-works.md 3.8): the whole name, word for word, and
    /// not as part of another place's ("Muir Beach Overlook" is not Muir Beach, "Golden Gate Bridge" not Golden Gate
    /// Beach). "Fort Funston Beach" may go by "Fort Funston", since that is a place's whole name too; a summit may not go by its park.
    static func names(_ text: String, place: String) -> Bool {
        let words = split(text)
        let another: Set<String> = ["overlook", "lookout", "vista", "bridge", "road", "street", "avenue", "boulevard", "drive", "lighthouse", "school", "station", "hotel",
            "house", "museum", "tower", "pier", "county"]
        return wanted(place).contains { name in
            words.indices.contains { i in
                i + name.count <= words.count && Array(words[i..<(i + name.count)]) == name && !(i + name.count < words.count && another.contains(words[i + name.count]))
            }
        }
    }

    private static func split(_ s: String) -> [String] { Hidden.key(s).split(separator: " ").map { $0 == "mt" ? "mount" : String($0) } }

    /// The names a file may use for a place: its own, and the shorter one that is a place's whole name too. None when
    /// the name says only what kind of place it is ("Vista Point").
    private static func wanted(_ place: String) -> [[String]] {
        let full = split(place)
        guard !nameWords(place).isEmpty else { return [] }
        let part: Set<String> = ["trail", "trailhead", "beach", "overlook"], whole: Set<String> = ["park", "beach", "heights", "hill", "hills", "point", "peak", "peaks",
            "mountain", "field", "bluff", "bluffs", "ridge", "canyon", "valley", "lake", "end", "headlands", "falls", "creek", "forest", "gardens"]
        if full.count > 2, part.contains(full.last!), whole.contains(full[full.count - 2]) || ["fort", "point", "mount", "lake"].contains(full[0]) { return [full, full.dropLast()] }
        return [full]
    }

    /// The pictures worth trying for a place, best by Commons quality first: files whose title names it, else ones whose
    /// category does and whose title says scenery. None is better than a picture of somewhere else.
    static func choices(_ images: [CommonsImage], place: String) -> [CommonsImage] {
        let usable = rank(images).filter { !offSubject($0.title) }
        let named = usable.filter { names($0.title, place: place) }
        return named.isEmpty ? usable.filter { i in scenic(i.title) && i.categories.contains { names($0, place: place) } } : named
    }

    // MARK: Pixels

    /// Measured from the pixels, so it runs the same anywhere.
    struct Looks: Equatable {
        var contrast: Double    // spread of brightness, 0 to 0.5
        var saturation: Double  // mean colourfulness, 0 to 1
        var calmTop: Double     // edge strength of the top third over the rest; sky or a horizon up top is calm (< 1)
    }

    static func looks(_ p: (rgb: [SIMD3<Double>], grey: [Double], width: Int, height: Int)) -> Looks {
        let n = Double(p.grey.count)
        let mean = p.grey.reduce(0, +) / n
        let contrast = (p.grey.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / n).squareRoot()
        let saturation = p.rgb.reduce(0) { a, c in let hi = max(c.x, c.y, c.z), lo = min(c.x, c.y, c.z); return a + (hi > 0 ? (hi - lo) / hi : 0) } / n
        let cut = p.height / 3
        func edges(_ rows: Range<Int>) -> Double {
            var sum = 0.0, count = 0.0
            for y in rows where y > 0 && y < p.height - 1 {
                for x in 1..<(p.width - 1) {
                    let i = y * p.width + x
                    sum += abs(p.grey[i - 1] + p.grey[i + 1] + p.grey[i - p.width] + p.grey[i + p.width] - 4 * p.grey[i]); count += 1
                }
            }
            return count > 0 ? sum / count : 0
        }
        let rest = edges(cut..<p.height)
        return Looks(contrast: contrast, saturation: saturation, calmTop: rest > 0 ? edges(0..<cut) / rest : 1)
    }

    /// The floors a hero photo has to clear: not flat or hazy, some colour, and sky or a horizon in the upper third.
    static func passes(_ l: Looks) -> Bool { l.contrast >= 0.13 && l.saturation >= 0.18 && l.calmTop <= 0.45 }

    /// Grey or colour pixels of an image, scaled down to at most `side` pixels on the long edge.
    static func pixels(_ image: CGImage, side: Int) -> (rgb: [SIMD3<Double>], grey: [Double], width: Int, height: Int) {
        let scale = Double(side) / Double(max(image.width, image.height))
        let w = max(1, Int(Double(image.width) * min(1, scale))), h = max(1, Int(Double(image.height) * min(1, scale)))
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var rgb: [SIMD3<Double>] = [], grey: [Double] = []
        rgb.reserveCapacity(w * h); grey.reserveCapacity(w * h)
        for i in stride(from: 0, to: bytes.count, by: 4) {
            let c = SIMD3(Double(bytes[i]), Double(bytes[i + 1]), Double(bytes[i + 2])) / 255
            rgb.append(c); grey.append(0.299 * c.x + 0.587 * c.y + 0.114 * c.z)
        }
        return (rgb, grey, w, h)
    }

    /// How sharp a picture is: the spread of its edges (variance of the Laplacian). Blurry pictures score low.
    static func sharpness(grey: [Double], width w: Int, height h: Int) -> Double {
        guard w > 2, h > 2 else { return 0 }
        var values: [Double] = []
        values.reserveCapacity((w - 2) * (h - 2))
        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) {
                let i = y * w + x
                values.append(grey[i - 1] + grey[i + 1] + grey[i - w] + grey[i + w] - 4 * grey[i])
            }
        }
        let mean = values.reduce(0, +) / Double(values.count)
        return values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)
    }

    /// The 3 to 5 main colours of a picture, most common first (k-means, seeded the same way every time).
    static func palette(_ rgb: [SIMD3<Double>], count k: Int = 5) -> [SIMD3<Double>] {
        guard !rgb.isEmpty else { return [] }
        let sorted = rgb.sorted { ($0.x + $0.y + $0.z) < ($1.x + $1.y + $1.z) }
        var centres = (0..<k).map { sorted[min(sorted.count - 1, ($0 * 2 + 1) * sorted.count / (2 * k))] }
        var groups = [Int](repeating: 0, count: rgb.count)
        for _ in 0..<12 {
            for (i, p) in rgb.enumerated() {
                groups[i] = centres.indices.min { simd_distance(p, centres[$0]) < simd_distance(p, centres[$1]) }!
            }
            var sums = [SIMD3<Double>](repeating: .zero, count: k), counts = [Int](repeating: 0, count: k)
            for (i, p) in rgb.enumerated() { sums[groups[i]] += p; counts[groups[i]] += 1 }
            for j in 0..<k where counts[j] > 0 { centres[j] = sums[j] / Double(counts[j]) }
        }
        var counts = [Int](repeating: 0, count: k)
        for g in groups { counts[g] += 1 }
        var picked: [SIMD3<Double>] = []
        for j in centres.indices.sorted(by: { counts[$0] > counts[$1] }) where counts[j] * 50 >= rgb.count {
            if !picked.contains(where: { simd_distance($0, centres[j]) < 0.12 }) { picked.append(centres[j]) }
        }
        return picked
    }

    static func hex(_ c: SIMD3<Double>) -> String {
        let v = (c * 255).rounded(.toNearestOrAwayFromZero)
        return String(format: "#%02x%02x%02x", Int(v.x), Int(v.y), Int(v.z))
    }

    static func image(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}

func simd_distance(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { let d = a - b; return (d * d).sum().squareRoot() }
