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

    init(_ gem: Gem) {
        id = gem.id; name = gem.name; kind = gem.kind.rawValue
        latitude = gem.candidate.latitude; longitude = gem.candidate.longitude; area = gem.area
        saved = false; visits = []
    }
    var gem: Gem {
        Gem(candidate: Candidate(id: id, name: name, kind: Kind(rawValue: kind) ?? .park, metres: 0, latitude: latitude, longitude: longitude), area: area)
    }
}

extension ModelContext {
    func place(for gem: Gem) -> Place {
        let id = gem.id
        if let p = try? fetch(FetchDescriptor<Place>(predicate: #Predicate { $0.id == id })).first { return p }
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
