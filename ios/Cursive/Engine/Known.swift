import CoreLocation
import Foundation
import os

/// The outdoor places people know: summits, parks, beaches, waterfalls and lights with an article of their own, how many
/// people read it a day, and a free photo. No map says that Mission Peak is the one everybody in San Jose names first;
/// this list does. It comes with the app, so nobody is asked and nobody waits. Names, points and kinds are from Wikidata
/// (CC0), the readers from Wikipedia's own counts, the photos from Commons, each with its author and licence.
enum Known {
    static let file = Bundle.main.url(forResource: "known", withExtension: "tsv")

    /// Those within this straight line, the nearest first.
    @concurrent static func around(_ here: CLLocation, radius: Double, file: URL? = file) async -> [Gem] {
        guard let file, let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return [] }
        let c = here.coordinate, high = radius / 111_320, wide = high / max(0.1, cos((abs(c.latitude) + high) * .pi / 180))
        return data.withUnsafeBytes { (all: UnsafeRawBufferPointer) -> [Gem] in
            /// The line this byte is in, and how far north it is.
            func line(at i: Int) -> (from: Int, to: Int, lat: Double)? {
                var a = i; while a > 0, all[a - 1] != 10 { a -= 1 }
                var b = i; while b < all.count, all[b] != 10 { b += 1 }
                var t = a; while t < b, all[t] != 9 { t += 1 }
                return Double(String(decoding: all[a..<t], as: UTF8.self)).map { (a, b, $0) }
            }
            // Sorted from south to north: half of what is left is ruled out by each look, and what lies behind is never read.
            var from = 0, end = all.count
            while from < end {
                let mid = (from + end) / 2
                guard let l = line(at: mid) else { return [] }
                if l.lat < c.latitude - high { from = l.to + 1 } else { end = l.from }
            }
            var out: [Gem] = []
            while from < all.count, let l = line(at: from), l.lat <= c.latitude + high {
                let line = all[from..<l.to]
                defer { from = l.to + 1 }
                guard let gem = gem(String(decoding: line, as: UTF8.self), wide: wide, here: here), gem.candidate.metres <= radius else { continue }
                out.append(gem)
            }
            return out.sorted { $0.candidate.metres < $1.candidate.metres }
        }
    }

    /// One line: latitude, longitude, kind, readers a day, height, id, name, county, photo, its author, its licence.
    static func gem(_ line: String, wide: Double = 360, here: CLLocation) -> Gem? {
        let f = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        guard f.count == 11, let lat = Double(f[0]), let lon = Double(f[1]), let kind = Kind(rawValue: f[2]) else { return nil }
        let across = abs(lon - here.coordinate.longitude)
        guard min(across, 360 - across) <= wide else { return nil }
        var c = Candidate(id: f[5], name: f[6], kind: kind, metres: CLLocation(latitude: lat, longitude: lon).distance(from: here), latitude: lat, longitude: lon)
        c.reads = Double(f[3]); c.ele = Double(f[4]); c.famous = true
        c.fine = kind == .nationalPark ? 0.9 : Abroad.states(c.name) ? 0.8 : Abroad.large(c.name) ? 0.65 : [.waterfall, .arch, .lighthouse, .beach].contains(kind) ? 0.65 : 0.55
        if !f[8].isEmpty { c.photoFile = f[8]; c.photoAuthor = f[9].isEmpty ? nil : f[9]; c.photoLicense = f[10].isEmpty ? nil : f[10]; c.photo = 0.7 }
        return Gem(candidate: c, area: f[7].isEmpty ? nil : f[7], shot: nil)
    }
}
