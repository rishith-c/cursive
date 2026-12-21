import Foundation

/// The kinds of place Cursive looks for: outdoors first, then the independent stops on the way. Free users get the first four.
enum Kind: String, CaseIterable, Codable, Sendable {
    case view, beach, park, cafe, trail, nationalPark, bakery, thrift, records, gear

    var title: String {
        switch self {
        case .view: "Viewpoints"; case .beach: "Beaches"; case .park: "Parks"; case .cafe: "Cafés"; case .trail: "Trails"
        case .nationalPark: "National parks"; case .bakery: "Bakeries"; case .thrift: "Thrift"; case .records: "Records"; case .gear: "Gear"
        }
    }
    /// One of these, in a sentence: "a bakery".
    var noun: String {
        switch self {
        case .view: "viewpoint"; case .beach: "beach"; case .park: "park"; case .cafe: "café"; case .trail: "trail"
        case .nationalPark: "national park"; case .bakery: "bakery"; case .thrift: "thrift shop"; case .records: "record shop"; case .gear: "outdoor gear shop"
        }
    }
    var free: Bool { [.view, .beach, .park, .cafe].contains(self) }
    /// How likely this kind of place is to be a find rather than an errand. Outdoors comes first.
    var weight: Double {
        switch self {
        case .view: 1.0
        case .beach, .trail, .nationalPark: 0.9
        case .park: 0.8
        case .records, .thrift, .bakery: 0.75
        case .cafe, .gear: 0.7
        }
    }
}

/// A place found nearby, before it is chosen.
struct Candidate: Hashable, Sendable {
    var id: String
    var name: String
    var kind: Kind
    var metres: Double
    var latitude: Double, longitude: Double
    var lookAround = false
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
        c.kind.weight + (c.lookAround ? 0.35 : 0) + 0.4 * max(0, 1 - c.metres / radius)
    }

    /// One place per name nearby, and never the same place twice.
    static func unique(_ all: [Candidate]) -> [Candidate] {
        var kept: [Candidate] = []
        for c in all.sorted(by: { $0.metres < $1.metres }) where !kept.contains(where: { same($0, c) }) { kept.append(c) }
        return kept
    }
    static func same(_ a: Candidate, _ b: Candidate) -> Bool {
        if a.id == b.id { return true }
        guard key(a.name) == key(b.name) else { return false }
        let metresPerDegree = 111_320.0, cosine = cos(a.latitude * .pi / 180)
        return hypot((a.latitude - b.latitude) * metresPerDegree, (a.longitude - b.longitude) * metresPerDegree * cosine) < 250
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
enum FreeTier {
    static let gemsPerDay = 3
    static let radii: [Double] = [2_000, 5_000]
    static let proRadii: [Double] = [2_000, 5_000, 10_000, 25_000]

    static let plansPerWeek = 1
    static let peoplePerPlan = 2

    /// Free users can plan one outing a week.
    static func canPlan(pro: Bool, plansThisWeek: Int) -> Bool { pro || plansThisWeek < plansPerWeek }
    /// How many people, you included, a plan can have.
    static func people(pro: Bool) -> Int? { pro ? nil : peoplePerPlan }
    static func week(_ date: Date, calendar: Calendar = .current) -> String {
        let d = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return "\(d.yearForWeekOfYear!)-W\(d.weekOfYear!)"
    }

    /// Free users can open three different gems a day. Opening one again does not count twice.
    static func canOpen(_ id: String, pro: Bool, openedToday: [String]) -> Bool {
        pro || openedToday.contains(id) || openedToday.count < gemsPerDay
    }
    static func day(_ date: Date, calendar: Calendar = .current) -> String {
        let d = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(d.year!)-\(d.month!)-\(d.day!)"
    }
}
