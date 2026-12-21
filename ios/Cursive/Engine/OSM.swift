import CoreLocation
import Foundation

/// Peaks, viewpoints, waterfalls, hot springs, beaches and swimming spots from OpenStreetMap.
/// One query per area, kept on the phone for five days, so the free public server is asked as little as possible.
enum OSM {
    static let credit = "© OpenStreetMap contributors"
    static let server = URL(string: "https://overpass-api.de/api/interpreter")!
    static let keep: TimeInterval = 5 * 86_400
    static let tiers: [Double] = [10_000, 25_000, 50_000, 80_000]

    static func query(lat: Double, lon: Double, radius: Double) -> String {
        let around = "(around:\(Int(radius)),\(lat),\(lon))"
        let filters = [#"node["natural"="peak"]["name"]"#, #"nwr["tourism"="viewpoint"]["name"]"#, #"nwr["waterway"="waterfall"]["name"]"#,
                       #"nwr["natural"="waterfall"]["name"]"#, #"nwr["natural"="hot_spring"]["name"]"#, #"nwr["natural"="beach"]["name"]"#,
                       #"nwr["leisure"="swimming_area"]["name"]"#]
        return "[out:json][timeout:25];(" + filters.map { $0 + around + ";" }.joined() + ");out center tags 600;"
    }

    static func kind(_ tags: [String: String]) -> Kind? {
        if tags["natural"] == "peak" { return .peak }
        if tags["waterway"] == "waterfall" || tags["natural"] == "waterfall" { return .waterfall }
        if tags["natural"] == "hot_spring" { return .hotSpring }
        if tags["leisure"] == "swimming_area" { return .swim }
        if tags["natural"] == "beach" { return .beach }
        if tags["tourism"] == "viewpoint" { return .view }
        return nil
    }

    /// "1234", "1234 m" or "4050 ft" as metres.
    static func metres(_ ele: String?) -> Double? {
        guard let ele, let m = (ele.contains(/\d,\d{3}/) ? ele.replacing(",", with: "") : ele.replacing(",", with: ".")).firstMatch(of: /-?\d+(\.\d+)?/), let n = Double(m.0) else { return nil }
        return ele.lowercased().contains("ft") || ele.contains("'") ? n * 0.3048 : n
    }

    struct Reply: Decodable {
        struct Element: Decodable {
            struct Spot: Decodable { var lat, lon: Double }
            var type: String, id: Int
            var lat, lon: Double?
            var center: Spot?
            var tags: [String: String]?
        }
        var elements: [Element]
    }

    static func parse(_ data: Data, from here: CLLocation) throws -> [Candidate] {
        try JSONDecoder().decode(Reply.self, from: data).elements.compactMap { e in
            guard let tags = e.tags, let name = tags["name"], let kind = kind(tags),
                  let lat = e.lat ?? e.center?.lat, let lon = e.lon ?? e.center?.lon else { return nil }
            return Candidate(id: "osm:\(e.type)/\(e.id)", name: name, kind: kind,
                             metres: CLLocation(latitude: lat, longitude: lon).distance(from: here), latitude: lat, longitude: lon,
                             ele: metres(tags["ele"]), famous: tags["wikipedia"] != nil || tags["wikidata"] != nil, osm: true)
        }
    }

    /// Places around here, from the cache when it is fresh.
    static func places(around here: CLLocation, radius: Double) async throws -> [Candidate] {
        let tier = tiers.first { $0 >= radius } ?? tiers.last!
        // Areas snap to a 0.05 degree grid (about 5 km), so nearby searches share one query.
        let lat = (here.coordinate.latitude * 20).rounded() / 20, lon = (here.coordinate.longitude * 20).rounded() / 20
        let file = URL.cachesDirectory.appending(path: "osm", directoryHint: .isDirectory).appending(path: "\(lat),\(lon),\(Int(tier)).json")
        if let date = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
           Date.now.timeIntervalSince(date) < keep, let data = try? Data(contentsOf: file) {
            return try parse(data, from: here)
        }
        var request = URLRequest(url: server, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("Cursive-prototype/0.1 (iOS app)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = ("data=" + query(lat: lat, lon: lon, radius: tier).addingPercentEncoding(withAllowedCharacters: .alphanumerics)!).data(using: .utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let found = try parse(data, from: here)
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
        return found
    }
}
