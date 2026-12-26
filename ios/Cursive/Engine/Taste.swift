import Foundation

/// What the person said they would get up for, in the first run. It decides which places lead Discover; nothing is hidden.
enum Taste: String, CaseIterable, Identifiable {
    case clouds, sunrise, water, trails, towns
    var id: String { rawValue }
    var words: String {
        switch self {
        case .clouds: "Standing above the clouds"
        case .sunrise: "A sunrise by the sea"
        case .water: "Waterfalls and wild swims"
        case .trails: "Trails nobody walks"
        case .towns: "Good coffee, old streets"
        }
    }
    var kinds: Set<Kind> {
        switch self {
        case .clouds: [.peak, .volcano, .view]
        case .sunrise: [.beach, .lighthouse, .cape, .island]
        case .water: [.waterfall, .swim, .hotSpring, .lake, .river, .spring]
        case .trails: [.trail, .park, .nationalPark, .natureReserve, .canyon, .arch]
        case .towns: [.cafe, .bakery, .historicSite, .bridge, .pier, .garden]
        }
    }

    /// About an hour's drive in a straight line, and the height above which a summit is a mountaineer's, in metres.
    static let hour = 70_000.0, alpine = 3_000.0

    static let key = "taste"
    static var chosen: Set<Taste> {
        get { Set((UserDefaults.standard.stringArray(forKey: key) ?? []).compactMap(Taste.init)) }
        set { UserDefaults.standard.set(newValue.map(\.rawValue).sorted(), forKey: key) }
    }

    /// The liked kinds first, each group in the order it had. With none of them among the cards, the best liked place
    /// from the rows leads, if it has a photo to show.
    static func lead(_ found: Feed.Found, liked: Set<Taste>) -> Feed.Found {
        let kinds = liked.reduce(into: Set<Kind>()) { $0.formUnion($1.kinds) }
        guard !kinds.isEmpty else { return found }
        var out = found
        out.cards = found.cards.filter { kinds.contains($0.kind) } + found.cards.filter { !kinds.contains($0.kind) }
        // Above the clouds is a matter of height: the summits lead, the highest first of those about an hour away that
        // are no alpine climb; the others after them, the nearest first.
        if liked.contains(.clouds) {
            let summits = out.cards.filter { [.peak, .volcano].contains($0.kind) }
            func easy(_ g: Gem) -> Bool { g.candidate.metres <= hour && (g.candidate.ele ?? 0) <= alpine }
            let first = summits.filter(easy).sorted { ($0.candidate.ele ?? 0) > ($1.candidate.ele ?? 0) }
            let then = summits.filter { !easy($0) }.sorted { $0.candidate.metres < $1.candidate.metres }
            out.cards = first + then + out.cards.filter { ![.peak, .volcano].contains($0.kind) }
        }
        if let first = out.cards.first, !kinds.contains(first.kind), let i = out.rows.firstIndex(where: { kinds.contains($0.kind) && $0.candidate.photoFile != nil }) {
            out.cards.insert(out.rows.remove(at: i), at: 0)
        }
        return out
    }
}
