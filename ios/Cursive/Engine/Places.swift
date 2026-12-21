import Foundation
import SwiftData

/// A gem kept on this phone: saved, or been to.
@Model final class Place {
    @Attribute(.unique) var id: String
    var name: String
    var kind: String
    var latitude: Double
    var longitude: Double
    var area: String?
    var saved: Bool
    var savedAt: Date?
    var visits: [Date]
    /// The last time you were here; a plain field so lists can filter on it.
    var lastVisit: Date?
    var shotData: Data?
    var ele: Double?

    init(_ gem: Gem) {
        id = gem.id; name = gem.name; kind = gem.kind.rawValue
        latitude = gem.candidate.latitude; longitude = gem.candidate.longitude; area = gem.area
        saved = false; visits = []; shotData = try? JSONEncoder().encode(gem.shot); ele = gem.candidate.ele
    }
    var gem: Gem {
        Gem(candidate: Candidate(id: id, name: name, kind: Kind(rawValue: kind) ?? .park, metres: 0, latitude: latitude, longitude: longitude, ele: ele), area: area,
            shot: shotData.flatMap { try? JSONDecoder().decode(Shot.self, from: $0) })
    }
}

extension Place {
    func visit(_ date: Date = .now) {
        guard !visits.contains(where: { abs($0.timeIntervalSince(date)) < 60 }) else { return }
        visits.append(date); lastVisit = max(lastVisit ?? date, date)
    }
    func unvisit(_ date: Date) {
        visits.removeAll { abs($0.timeIntervalSince(date)) < 60 }
        lastVisit = visits.max()
    }
}

extension ModelContainer {
    /// Everything Cursive keeps on this phone: places and outings. No CloudKit sync, even if the app gets the entitlement.
    static func cursive(at url: URL? = nil) throws -> ModelContainer {
        let schema = Schema([Place.self, Outing.self, OutingTrack.self])
        let config = url.map { ModelConfiguration(schema: schema, url: $0, cloudKitDatabase: .none) } ?? ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: config)
    }
}

extension ModelContext {
    /// The stored place, if it was ever saved or visited. Reading never stores anything.
    func existing(_ gem: Gem) -> Place? {
        let id = gem.id
        return try? fetch(FetchDescriptor<Place>(predicate: #Predicate { $0.id == id })).first
    }
    /// The stored place, made when something is first kept about it.
    func place(for gem: Gem) -> Place {
        if let p = existing(gem) { return p }
        let p = Place(gem); insert(p); return p
    }
}

/// The gems a free account opened today.
enum Opened {
    static func today(_ now: Date = .now) -> [String] { UserDefaults.standard.stringArray(forKey: "opened " + FreeTier.day(now)) ?? [] }
    static func add(_ id: String, _ now: Date = .now) {
        let list = today(now)
        if !list.contains(id) { UserDefaults.standard.set(list + [id], forKey: "opened " + FreeTier.day(now)) }
    }
}
