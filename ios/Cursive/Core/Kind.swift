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
        case .peak: tr("Peaks"); case .view: tr("Viewpoints"); case .waterfall: tr("Waterfalls"); case .hotSpring: tr("Hot springs")
        case .swim: tr("Swimming spots"); case .beach: tr("Beaches"); case .trail: tr("Trails"); case .park: tr("Parks")
        case .nationalPark: tr("National parks"); case .cafe: tr("Cafés"); case .bakery: tr("Bakeries"); case .thrift: tr("Thrift")
        case .records: tr("Records"); case .gear: tr("Gear"); case .volcano: tr("Volcanoes"); case .geyser: tr("Geysers")
        case .arch: tr("Rock arches"); case .cave: tr("Caves"); case .lighthouse: tr("Lighthouses"); case .natureReserve: tr("Nature reserves")
        case .garden: tr("Gardens"); case .pier: tr("Piers"); case .bridge: tr("Bridges"); case .historicSite: tr("Historic sites")
        case .island: tr("Islands"); case .lake: tr("Lakes"); case .wetland: tr("Wetlands"); case .cape: tr("Capes")
        case .canyon: tr("Canyons"); case .river: tr("Rivers"); case .spring: tr("Springs"); case .place: tr("Places")
        }
    }
    /// One of these, in a sentence: "a bakery".
    var noun: String {
        switch self {
        case .peak: tr("peak"); case .view: tr("viewpoint"); case .waterfall: tr("waterfall"); case .hotSpring: tr("hot spring")
        case .swim: tr("swimming spot"); case .beach: tr("beach"); case .trail: tr("trail"); case .park: tr("park")
        case .nationalPark: tr("national park"); case .cafe: tr("café"); case .bakery: tr("bakery"); case .thrift: tr("thrift shop")
        case .records: tr("record shop"); case .gear: tr("outdoor gear shop"); case .volcano: tr("volcano"); case .geyser: tr("geyser")
        case .arch: tr("rock arch"); case .cave: tr("cave"); case .lighthouse: tr("lighthouse"); case .natureReserve: tr("nature reserve")
        case .garden: tr("garden"); case .pier: tr("pier"); case .bridge: tr("bridge"); case .historicSite: tr("historic site")
        case .island: tr("island"); case .lake: tr("lake"); case .wetland: tr("wetland"); case .cape: tr("cape")
        case .canyon: tr("canyon"); case .river: tr("river"); case .spring: tr("spring"); case .place: tr("place")
        }
    }
    /// The same standing alone or first in a line: "Bakery".
    var name: String {
        switch self {
        case .peak: tr("Peak"); case .view: tr("Viewpoint"); case .waterfall: tr("Waterfall"); case .hotSpring: tr("Hot spring")
        case .swim: tr("Swimming spot"); case .beach: tr("Beach"); case .trail: tr("Trail"); case .park: tr("Park")
        case .nationalPark: tr("National park"); case .cafe: tr("Café"); case .bakery: tr("Bakery"); case .thrift: tr("Thrift shop")
        case .records: tr("Record shop"); case .gear: tr("Outdoor gear shop"); case .volcano: tr("Volcano"); case .geyser: tr("Geyser")
        case .arch: tr("Rock arch"); case .cave: tr("Cave"); case .lighthouse: tr("Lighthouse"); case .natureReserve: tr("Nature reserve")
        case .garden: tr("Garden"); case .pier: tr("Pier"); case .bridge: tr("Bridge"); case .historicSite: tr("Historic site")
        case .island: tr("Island"); case .lake: tr("Lake"); case .wetland: tr("Wetland"); case .cape: tr("Cape")
        case .canyon: tr("Canyon"); case .river: tr("River"); case .spring: tr("Spring"); case .place: tr("Place")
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
