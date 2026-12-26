import Foundation

/// The kinds of place Cursive looks for: outdoors first, then the independent stops on the way.
enum Kind: String, CaseIterable, Codable, Sendable {
    case peak, view, waterfall, hotSpring, swim, beach, trail, park, nationalPark, cafe, bakery, thrift, records, gear
    /// In our places database too (docs/brief-v1.md 5A4); `place` is any kind this build does not know.
    case volcano, geyser, arch, cave, lighthouse, natureReserve, garden, pier, bridge, historicSite, island, lake, wetland, cape, canyon, river, spring, place

    /// Kinds that are outside, where the real place in 3D beats a street picture.
    static let outdoors: Set<Kind> = Set(allCases).subtracting([.cafe, .bakery, .thrift, .records, .gear, .pier, .bridge, .historicSite, .place])

    var title: String {
        switch self {
        case .peak: "Peaks"; case .view: "Viewpoints"; case .waterfall: "Waterfalls"; case .hotSpring: "Hot springs"
        case .swim: "Swimming spots"; case .beach: "Beaches"; case .trail: "Trails"; case .park: "Parks"
        case .nationalPark: "National parks"; case .cafe: "Cafés"; case .bakery: "Bakeries"; case .thrift: "Thrift"
        case .records: "Records"; case .gear: "Gear"
        default: noun.capitalized + "s"
        }
    }
    /// One of these, in a sentence: "a bakery".
    var noun: String {
        switch self {
        case .peak: "peak"; case .view: "viewpoint"; case .waterfall: "waterfall"; case .hotSpring: "hot spring"
        case .swim: "swimming spot"; case .beach: "beach"; case .trail: "trail"; case .park: "park"
        case .nationalPark: "national park"; case .cafe: "café"; case .bakery: "bakery"; case .thrift: "thrift shop"
        case .records: "record shop"; case .gear: "outdoor gear shop"
        case .volcano: "volcano"; case .geyser: "geyser"; case .arch: "rock arch"; case .cave: "cave"; case .lighthouse: "lighthouse"
        case .natureReserve: "nature reserve"; case .garden: "garden"; case .pier: "pier"; case .bridge: "bridge"
        case .historicSite: "historic site"; case .island: "island"; case .lake: "lake"; case .wetland: "wetland"; case .cape: "cape"
        case .canyon: "canyon"; case .river: "river"; case .spring: "spring"; case .place: "place"
        }
    }
    /// How likely this kind of place is to be a find rather than an errand. Outdoors comes first.
    var weight: Double {
        switch self {
        case .peak, .view, .waterfall, .hotSpring, .volcano, .geyser, .arch, .canyon: 1.0
        case .lighthouse, .cave, .cape, .lake, .island: 0.9
        case .natureReserve, .garden, .wetland, .river, .spring: 0.8
        case .pier, .bridge, .historicSite, .place: 0.7
        case .swim, .beach, .trail, .nationalPark: 0.9
        case .park: 0.8
        case .records, .thrift, .bakery: 0.75
        case .cafe, .gear: 0.7
        }
    }
}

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
    /// Came from OpenStreetMap, which must then be credited.
    var osm = false
    /// How good its photo is, 0 to 1. The photo is the product.
    var photo = 0.0
    /// Its photo in our database: the Commons file name, its author and licence.
    var photoFile: String? = nil
    var photoAuthor: String? = nil
    var photoLicense: String? = nil
}

enum Hidden {
    /// The biggest chains in the US. A gem is never one of these.
    static let chains: [String] = [
        "mcdonalds", "starbucks", "chick fil a", "taco bell", "wendys", "dunkin", "dunkin donuts", "burger king", "subway", "dominos",
        "chipotle", "sonic", "pizza hut", "panera bread", "kfc", "popeyes", "arbys", "little caesars", "dairy queen", "jack in the box",
        "panda express", "papa johns", "whataburger", "jimmy johns", "five guys", "zaxbys", "wingstop", "culvers", "raising canes",
        "olive garden", "applebees", "chilis", "texas roadhouse", "ihop", "dennys", "red lobster", "outback steakhouse", "cracker barrel",
        "buffalo wild wings", "red robin", "longhorn steakhouse", "the cheesecake factory", "cheesecake factory", "pf changs", "p f changs", "hooters",
        "waffle house", "bojangles", "krispy kreme", "tim hortons", "peets coffee", "peets coffee tea", "caribou coffee",
        "the coffee bean tea leaf", "coffee bean tea leaf", "dutch bros", "dutch bros coffee", "tropical smoothie cafe", "smoothie king",
        "jamba", "jamba juice", "auntie annes", "cinnabon", "baskin robbins", "cold stone creamery", "insomnia cookies", "crumbl",
        "crumbl cookies", "nothing bundt cakes", "einstein bros bagels", "brueggers bagels", "au bon pain",
        "corner bakery", "corner bakery cafe", "le pain quotidien", "paris baguette", "tous les jours", "potbelly", "jersey mikes",
        "firehouse subs", "qdoba", "moes southwest grill", "del taco", "el pollo loco", "carls jr", "hardees", "white castle",
        "steak n shake", "shake shack", "in n out burger", "in n out", "habit burger", "the habit burger grill", "noodles company",
        "sweetgreen", "cava", "chuck e cheese", "dave busters", "walmart", "target", "costco", "sams club", "kroger", "safeway",
        "whole foods market", "trader joes", "albertsons", "publix", "h e b", "aldi", "lidl", "walgreens", "cvs", "cvs pharmacy",
        "rite aid", "7 eleven", "circle k", "home depot", "the home depot", "lowes", "best buy", "macys", "kohls", "nordstrom",
        "tj maxx", "marshalls", "ross dress for less", "old navy", "gap", "barnes noble", "apple", "apple store", "ikea", "petco",
        "petsmart", "dollar tree", "dollar general", "family dollar", "ulta beauty", "sephora", "bath body works", "gamestop",
        "staples", "office depot", "michaels", "jo ann", "hobby lobby", "dicks sporting goods", "rei", "patagonia", "the north face", "columbia", "goodwill", "salvation army", "savers", "value village", "plato s closet", "platos closet", "buffalo exchange", "crossroads trading", "guitar center", "fye", "planet fitness",
        "24 hour fitness", "la fitness", "equinox", "orangetheory fitness", "regal", "amc", "cinemark", "marriott", "hilton",
        "holiday inn", "best western", "hampton inn", "motel 6", "la quinta", "chevron", "shell", "exxon", "mobil", "bp", "arco",
        "76", "valero", "chase", "chase bank", "bank of america", "wells fargo", "citibank", "us bank",
    ]
    /// Chains whose name is also an ordinary word, so "Target Range Park" is not taken for Target.
    static let common: Set<String> = ["target", "subway", "sonic", "shell", "chase", "gap", "apple", "staples", "regal", "jamba", "76", "bp", "rei", "columbia", "patagonia", "savers"]

    /// The name without case, accents or punctuation: "Peet's Coffee & Tea" is "peets coffee tea".
    static func key(_ name: String) -> String {
        let plain = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
            .replacing("’", with: "").replacing("'", with: "")
        let words = plain.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        return words.joined(separator: " ")
    }
    static func isChain(_ name: String) -> Bool {
        let k = key(name)
        return chains.contains { c in k == c || (!common.contains(c) && k.hasPrefix(c + " ")) }
    }

    /// Higher is more of a find. Kind, a real street view to show, and nearer is better.
    static func score(_ c: Candidate, radius: Double) -> Double {
        c.kind.weight + 0.5 * max(c.photo, c.lookAround ? 0.3 : 0) + 0.4 * max(0, 1 - c.metres / radius)
            - (c.famous ? 0.25 : 0) + 0.2 * min(1, (c.ele ?? 0) / 800)
    }

    /// One place per name nearby, keeping the first of each (nearest), but its height and fame from any copy., and never the same place twice.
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

    /// The best places with no chains, no repeats, and a mix of kinds: each further place of a kind counts for less.
    static func rank(_ all: [Candidate], radius: Double, count: Int) -> [Candidate] {
        var left = unique(all.filter { !isChain($0.name) && $0.metres <= radius }), picked: [Candidate] = [], used: [Kind: Int] = [:]
        while picked.count < count, !left.isEmpty {
            let best = left.indices.max { a, b in value(left[a]) < value(left[b]) }!
            let c = left.remove(at: best)
            picked.append(c); used[c.kind, default: 0] += 1
        }
        return picked
        func value(_ c: Candidate) -> Double { score(c, radius: radius) - 0.3 * Double(used[c.kind] ?? 0) }
    }
}

/// What a free account can do.
/// The free limits, all in one place (docs/pricing.md). Joining a plan is always free, and any plan can have any
/// number of guests: the invite is how Cursive spreads. Discover, asking,
/// place pages and saving are free without a limit; free is limited on making plans, on the places whose sky is watched,
/// on the weekend picks, the list of best mornings and the terrain styles.
enum FreeTier {
    static let plansPerWeek = 1
    static let watchedPlaces = 1
    static let weekendPicks = 1
    /// Best mornings: the first of the list in full; the rest with Pro.
    static let bestMornings = 1
    /// Guests a plan can have: no limit, free or Pro.
    static let guestsPerPlan: Int? = nil

    /// Free users can make one plan a week.
    static func canPlan(pro: Bool, plansThisWeek: Int) -> Bool { pro || plansThisWeek < plansPerWeek }
    /// The watched places that send alerts: all with Pro, else the first watched. When Pro ends the others are kept and
    /// wait; nothing is deleted.
    static func active(_ watched: [Watched], pro: Bool) -> [Watched] { pro ? watched : Array(watched.prefix(watchedPlaces)) }
    static func canWatch(pro: Bool, watching: Int) -> Bool { pro || watching < watchedPlaces }
    /// The light of the coming day: free for the first place it is slid on, every place with Pro.
    static func canSlide(pro: Bool, place: String, first: String) -> Bool { pro || first.isEmpty || first == place }
    /// The weekend picks this account sees; a Friday told with them is its own place's alert, so it is not counted.
    static func picks(_ all: [SkyPick], pro: Bool) -> [SkyPick] { pro ? all : all.filter(\.friday) + all.filter { !$0.friday }.prefix(weekendPicks) }
    static func mornings(_ all: [BestMornings.Morning], pro: Bool) -> [BestMornings.Morning] { pro ? all : Array(all.prefix(bestMornings)) }
    /// How many people, you included, a plan can have; nil is no limit.
    static func people(pro: Bool) -> Int? { guestsPerPlan.map { $0 + 1 } }
    static func week(_ date: Date, calendar: Calendar = .current) -> String {
        let d = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return "\(d.yearForWeekOfYear!)-W\(d.weekOfYear!)"
    }
}
