#if DEBUG
// Debug and tests only: the app reads places from our own database (docs/brief-v1.md 5A2).
import CoreLocation
import Foundation

/// Peaks, viewpoints, waterfalls, hot springs, beaches and swimming spots from OpenStreetMap.
/// One query per area, kept on the phone for five days, so the free public server is asked as little as possible.
enum OSM {
    static let credit = "© OpenStreetMap contributors"
    /// Public Overpass servers, tried in turn. Before launch this needs our own copy or a paid host (Rishith decides).
    static let servers = [URL(string: "https://overpass-api.de/api/interpreter")!, URL(string: "https://overpass.private.coffee/api/interpreter")!]
    static let keep: TimeInterval = 5 * 86_400
    static let tiers: [Double] = [10_000, 25_000, 50_000, 80_000]

    static func query(lat: Double, lon: Double, radius: Double) -> String {
        let around = "(around:\(Int(radius)),\(lat),\(lon))"
        // Points are nodes; only beaches and swimming areas are often drawn as shapes. Kept light for the public server.
        let filters = [#"node["natural"="peak"]["name"]"#, #"node["tourism"="viewpoint"]["name"]"#, #"node["waterway"="waterfall"]["name"]"#,
                       #"node["natural"="waterfall"]["name"]"#, #"node["natural"="hot_spring"]["name"]"#, #"nwr["natural"="beach"]["name"]"#,
                       #"nwr["leisure"="swimming_area"]["name"]"#]
        return "[out:json][timeout:25];(" + filters.map { $0 + around + ";" }.joined() + ");out center tags qt 400;"
    }

    /// The useful line of an Overpass error page or remark.
    static func why(_ bytes: Data) -> String {
        let text = String(decoding: bytes, as: UTF8.self)
        if let m = text.firstMatch(of: /"remark"\s*:\s*"([^"]*)"/) { return String(m.1) }
        let plain = text.replacing(/<[^>]+>/, with: " ").replacing(/\s+/, with: " ")
        if let r = plain.range(of: "Error") { return String(plain[r.lowerBound...].prefix(200)) }
        return String(plain.prefix(200))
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
        var remark: String?
    }

    static func parse(_ data: Data, from here: CLLocation) throws -> [Candidate] {
        let reply = try JSONDecoder().decode(Reply.self, from: data)
        // A busy server answers with an empty list and a remark like "runtime error: Query timed out": that is a failure, not an empty map.
        if let remark = reply.remark, remark.lowercased().contains("error") { throw NSError(domain: "Overpass", code: 1, userInfo: [NSLocalizedDescriptionKey: remark]) }
        return reply.elements.compactMap { e in
            guard let tags = e.tags, let name = tags["name"], let kind = kind(tags), Access.open(name, kind: kind, tags: tags),
                  let lat = e.lat ?? e.center?.lat, let lon = e.lon ?? e.center?.lon else { return nil }
            return Candidate(id: "osm:\(e.type)/\(e.id)", name: name, kind: kind,
                             metres: CLLocation(latitude: lat, longitude: lon).distance(from: here), latitude: lat, longitude: lon,
                             ele: metres(tags["ele"]), famous: tags["wikipedia"] != nil || tags["wikidata"] != nil, osm: true)
        }
    }

    /// Debug only: a fixed Overpass reply used instead of the network (set by the dump's -osmfixture).
    nonisolated(unsafe) static var fixture: Data?

    /// Places around here, from the cache when it is fresh.
    static func places(around here: CLLocation, radius: Double) async throws -> [Candidate] {
        if let fixture { return try parse(fixture, from: here) }
        let tier = tiers.first { $0 >= radius } ?? tiers.last!
        // Areas snap to a 0.05 degree grid (about 5 km), so nearby searches share one query.
        let lat = (here.coordinate.latitude * 20).rounded() / 20, lon = (here.coordinate.longitude * 20).rounded() / 20
        let file = URL.cachesDirectory.appending(path: "osm", directoryHint: .isDirectory).appending(path: "\(lat),\(lon),\(Int(tier)).json")
        if let date = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
           Date.now.timeIntervalSince(date) < keep, let data = try? Data(contentsOf: file) {
            return try parse(data, from: here)
        }
        let body = ("data=" + query(lat: lat, lon: lon, radius: tier).addingPercentEncoding(withAllowedCharacters: .alphanumerics)!).data(using: .utf8)
        var data = Data(), failure: Error = URLError(.cannotConnectToHost), tried: [String] = []
        // When a server is busy, wait and try again, twice as long each time, as Overpass asks.
        // At most about a minute in all, then the search goes on with Apple Maps alone and says so.
        let plan: [(URL, Double)] = [(servers[0], 0), (servers[1], 0), (servers[0], 3), (servers[1], 3)]
        attempts: for (server, wait) in plan {
            do {
                if wait > 0 { try await Task.sleep(for: .seconds(wait)) }
                var request = URLRequest(url: server, timeoutInterval: 15)
                request.httpMethod = "POST"
                request.setValue("Cursive-prototype/0.1 (iOS app)", forHTTPHeaderField: "User-Agent")
                request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
                request.httpBody = body
                do {
                    let (bytes, response) = try await URLSession.shared.data(for: request)
                    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                    if code == 200, (try? parse(bytes, from: here)) != nil { data = bytes; break attempts }
                    failure = NSError(domain: "Overpass", code: code, userInfo: [NSLocalizedDescriptionKey: "\(code) " + why(bytes)])
                } catch { failure = error }
                tried.append("\(server.host!): \(failure.localizedDescription.prefix(220))")
            }
        }
        if data.isEmpty { throw NSError(domain: "Overpass", code: 2, userInfo: [NSLocalizedDescriptionKey: tried.joined(separator: " | ")]) }
        let found = try parse(data, from: here)
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
        return found
    }
}
#endif
