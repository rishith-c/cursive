import Foundation

/// A place found nearby, before it is chosen.
struct Candidate: Hashable, Codable, Sendable {
    var id: String
    var name: String
    var kind: Kind
    var metres: Double
    var latitude: Double, longitude: Double
    var lookAround = false
    /// Summit or spot height in metres, from OpenStreetMap.
    var ele: Double? = nil
    /// Has a Wikipedia page: well known, so likely crowded.
    var famous = false
    /// How many people read that page a day.
    var reads: Double? = nil
    /// Its point is where one drives to: Apple Maps has a park at its entrance, the others at its middle.
    var gate: Bool? = nil
    /// Came from OpenStreetMap, which must then be credited.
    var osm = false
    /// How good its photo is, 0 to 1. The photo is the product.
    var photo = 0.0
    /// How good our own list finds the place, 0 to 1. A place from Apple's maps has the middle.
    var quality: Double { get { fine ?? 0.55 } set { fine = newValue } }
    var fine: Double? = nil
    /// Its photo in our database: the Commons file name, its author and licence.
    var photoFile: String? = nil
    var photoAuthor: String? = nil
    var photoLicense: String? = nil
    /// The name of its time zone, "Asia/Tokyo", where a map said it.
    var zone: String? = nil
}

enum Hidden {
    /// The name without case, accents or punctuation: "Goat’s Peak & View" is "goats peak view".
    static func key(_ name: String) -> String {
        let plain = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
            .replacing("’", with: "").replacing("'", with: "")
        let words = plain.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        return words.joined(separator: " ")
    }

    /// Higher is more of a find. Kind, a real street view to show, and nearer is better.
    static func score(_ c: Candidate, radius: Double) -> Double {
        c.kind.weight + 0.5 * max(c.photo, c.lookAround ? 0.3 : 0) + 0.4 * max(0, 1 - c.metres / radius)
            - (c.famous ? 0.25 : 0) + 0.2 * min(1, (c.ele ?? 0) / 800)
    }

    /// One place per name nearby, never the same twice: the nearest of each, with its height and fame from any copy.
    static func unique(_ all: [Candidate]) -> [Candidate] {
        var kept: [Candidate] = []
        for c in all.sorted(by: { $0.metres < $1.metres }) {
            if let i = kept.firstIndex(where: { same($0, c) }) {
                kept[i].ele = kept[i].ele ?? c.ele; kept[i].famous = kept[i].famous || c.famous; kept[i].osm = kept[i].osm || c.osm
            } else { kept.append(c) }
        }
        return kept
    }
    static func same(_ a: Candidate, _ b: Candidate) -> Bool {
        if a.id == b.id { return true }
        guard key(a.name) == key(b.name) else { return false }
        let metresPerDegree = 111_320.0, cosine = cos(a.latitude * .pi / 180)
        // A beach, park or trail can stretch for kilometres, with several map entries along it.
        let reach: Double = [.beach, .park, .nationalPark, .trail].contains(a.kind) ? 3_000 : 250
        return hypot((a.latitude - b.latitude) * metresPerDegree, (a.longitude - b.longitude) * metresPerDegree * cosine) < reach
    }

    /// The best places with no repeats, and a mix of kinds: each further place of a kind counts for less.
    static func rank(_ all: [Candidate], radius: Double, count: Int) -> [Candidate] {
        var left = unique(all.filter { $0.metres <= radius }), picked: [Candidate] = [], used: [Kind: Int] = [:]
        while picked.count < count, !left.isEmpty {
            let best = left.indices.max { a, b in value(left[a]) < value(left[b]) }!
            let c = left.remove(at: best)
            picked.append(c); used[c.kind, default: 0] += 1
        }
        return picked
        func value(_ c: Candidate) -> Double { score(c, radius: radius) - 0.3 * Double(used[c.kind] ?? 0) }
    }
}

/// What still opens for someone whose membership ends while the app is open: from its next start they meet the prices
/// (docs/pricing.md; there is no free version). They keep looking around and saving; plans, watched places, weekend picks,
/// and best mornings are limited. A plan can have any number of guests: the invite is how Cursive spreads.
enum FreeTier {
    static let plansPerWeek = 1
    static let watchedPlaces = 1
    static let weekendPicks = 1
    /// Best mornings: the first of the list in full; the rest for members.
    static let bestMornings = 1

    /// Free users can make one plan a week.
    static func canPlan(pro: Bool, plansThisWeek: Int) -> Bool { pro || plansThisWeek < plansPerWeek }
    /// The watched places that send alerts: all for members, else the first watched. When a membership ends the others
    /// are kept and wait; nothing is deleted.
    static func active(_ watched: [Watched], pro: Bool) -> [Watched] { pro ? watched : Array(watched.prefix(watchedPlaces)) }
    static func canWatch(pro: Bool, watching: Int) -> Bool { pro || watching < watchedPlaces }
    /// The weekend picks this account sees; a Friday told with them is its own place's alert, so it is not counted.
    static func picks(_ all: [SkyPick], pro: Bool) -> [SkyPick] { pro ? all : all.filter(\.friday) + all.filter { !$0.friday }.prefix(weekendPicks) }
    static func mornings(_ all: [BestMornings.Morning], pro: Bool) -> [BestMornings.Morning] { pro ? all : Array(all.prefix(bestMornings)) }
    static func week(_ date: Date, calendar: Calendar = .current) -> String {
        let d = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return "\(d.yearForWeekOfYear!)-W\(d.weekOfYear!)"
    }
}
