import Foundation

/// One place from our own database (docs/brief-v1.md 5A).
struct PlaceRow: Decodable, Equatable, Sendable {
    var id: String
    var kind: String
    var name: String
    var lat: Double, lon: Double
    var ele_m: Double?
    var region: String?
    var quality: Double?
    var known: Bool?
    var photo_file: String?
    var photo_author: String?
    var photo_license: String?
    var distance_km: Double?
    /// How well its name goes with the words asked for.
    var score: Double?
}

/// Why places could not be had. Said to no one as it stands: the screens choose their own words.
enum PlacesError: Error, Equatable {
    /// No connection at all.
    case offline
    /// The server asks this address to wait (300 calls a minute).
    case slowDown
    /// No answer within the limit, twice; or the server failed.
    case unreachable
    /// No address or key in this build.
    case notSetUp
}

/// `search_places` and `get_places` on our server, with the publishable key and no account. The words and the position go
/// in the body, never in the address, and nothing here logs them.
struct PlacesAPI: Sendable {
    var base: URL?
    var key: String?
    var send: @Sendable (URLRequest) async throws -> (Data, URLResponse)
    #if DEBUG
    /// Debug only: a fixed reply for asks (set by the dump's -osmfixture), so tests do not depend on the server.
    nonisolated(unsafe) static var fixture: Data?
    #endif
    /// Where our places come from, as their licences ask.
    static let credit = "© OpenStreetMap contributors"
    /// Each call waits this long, then tries once more.
    static let limit: TimeInterval = 6

    static var live: PlacesAPI {
        var api = PlacesAPI(
            base: (Bundle.main.object(forInfoDictionaryKey: "CursivePlacesURL") as? String).flatMap { $0.hasPrefix("https://") ? URL(string: $0) : nil },
            key: (Bundle.main.object(forInfoDictionaryKey: "CursivePlacesKey") as? String).flatMap { $0.isEmpty || $0.hasPrefix("$(") ? nil : $0 },
            send: { try await URLSession.shared.data(for: $0) })
        #if DEBUG
        if let rows = fixture {
            // The fixture answers like the server: only the kinds asked for, and only photo places when asked.
            api.base = api.base ?? URL(string: "https://fixture.test"); api.key = api.key ?? "fixture"
            api.send = { r in
                let body = (try? JSONSerialization.jsonObject(with: r.httpBody ?? Data())) as? [String: Any] ?? [:]
                let kinds = body["kinds"] as? [String], photo = body["photo_only"] as? Bool ?? false
                let all = (try? JSONSerialization.jsonObject(with: rows)) as? [[String: Any]] ?? []
                let kept = all.filter { (kinds == nil || kinds!.contains($0["kind"] as? String ?? "")) && (!photo || $0["photo_file"] is String) }
                return (try JSONSerialization.data(withJSONObject: kept), HTTPURLResponse(url: r.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
        }
        #endif
        return api
    }

    struct Search: Encodable, Sendable {
        var q: String?
        var near_lat: Double?, near_lon: Double?
        var radius_km: Double = 150
        var kinds: [String]?
        var hidden_first = false
        var photo_only = false
        var lim = 30
    }

    func search(_ s: Search) async throws -> [PlaceRow] {
        var s = s
        s.radius_km = min(500, max(1, s.radius_km)); s.lim = min(30, max(1, s.lim))
        return try await call("rpc/search_places", body: s)
    }

    func get(_ ids: [String]) async throws -> [PlaceRow] {
        struct Body: Encodable { var ids: [String] }
        return try await call("rpc/get_places", body: Body(ids: Array(ids.prefix(50))))
    }

    private func call(_ path: String, body: some Encodable) async throws -> [PlaceRow] {
        guard let base, let key else { throw PlacesError.notSetUp }
        var r = URLRequest(url: base.appending(path: "rest/v1/" + path), timeoutInterval: Self.limit)
        r.httpMethod = "POST"
        r.setValue(key, forHTTPHeaderField: "apikey")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONEncoder().encode(body)
        var tries = 0
        while true {
            tries += 1
            do {
                let (data, response) = try await send(r)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                if status == 200 { return try Self.decode(data) }
                if String(decoding: data, as: UTF8.self).lowercased().contains("slow down") || status == 429 { throw PlacesError.slowDown }
                if status >= 500, tries < 2 { continue }
                throw PlacesError.unreachable
            } catch let e as URLError {
                if [.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff].contains(e.code) { throw PlacesError.offline }
                if tries < 2, e.code != .cancelled { continue }
                throw e.code == .cancelled ? e : PlacesError.unreachable
            }
        }
    }

    /// Rows as the server sends them; a row that does not read is left out, not the whole reply.
    static func decode(_ data: Data) throws -> [PlaceRow] {
        struct Maybe: Decodable { var row: PlaceRow?; init(from d: Decoder) throws { row = try? PlaceRow(from: d) } }
        guard let rows = try? JSONDecoder().decode([Maybe].self, from: data) else { throw PlacesError.unreachable }
        return rows.compactMap(\.row)
    }
}

extension Kind {
    /// The database's word for a kind: "hot_spring". nil for kinds only Apple Maps has (cafés and shops).
    var server: [String] {
        switch self {
        case .swim: ["lake", "river", "spring"]
        case .nationalPark: ["nature_reserve"]
        case .cafe, .bakery, .thrift, .records, .gear: []
        case .place: []
        default: [rawValue.replacing(/[A-Z]/) { "_" + $0.output.lowercased() }]
        }
    }
    /// The kind a database row names; one this build does not know is a plain place.
    init(server: String) {
        let camel = server.split(separator: "_").enumerated().map { $0 == 0 ? String($1) : $1.capitalized }.joined()
        self = Kind(rawValue: camel).flatMap { $0.server.isEmpty ? nil : $0 } ?? .place
    }
}

extension Candidate {
    init(_ row: PlaceRow) {
        self.init(id: row.id, name: row.name, kind: Kind(server: row.kind), metres: (row.distance_km ?? 0) * 1_000, latitude: row.lat, longitude: row.lon,
                  ele: row.ele_m, famous: row.known ?? false, osm: true, photo: row.photo_file == nil ? 0 : row.quality ?? 0.5)
        photoFile = row.photo_file; photoAuthor = row.photo_author; photoLicense = row.photo_license
        if let q = row.quality { quality = q }
    }
}
