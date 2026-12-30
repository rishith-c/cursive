import Foundation

/// What the person said they would get up for, in the first run. It counts when places are chosen; nothing is hidden.
enum Taste: String, CaseIterable, Identifiable {
    case clouds, sunrise, water, trails
    var id: String { rawValue }
    var words: String {
        switch self {
        case .clouds: tr("Standing above the clouds")
        case .sunrise: tr("A sunrise by the sea")
        case .water: tr("Waterfalls and wild swims")
        case .trails: tr("Trails nobody walks")
        }
    }
    var kinds: Set<Kind> {
        switch self {
        case .clouds: [.peak, .volcano, .view]
        case .sunrise: [.beach, .lighthouse, .cape, .island]
        case .water: [.waterfall, .swim, .hotSpring, .lake, .river, .spring]
        case .trails: [.trail, .park, .nationalPark, .natureReserve, .canyon, .arch]
        }
    }

    static let key = "taste"
    static var chosen: Set<Taste> {
        get { Set((UserDefaults.standard.stringArray(forKey: key) ?? []).compactMap(Taste.init)) }
        set { UserDefaults.standard.set(newValue.map(\.rawValue).sorted(), forKey: key) }
    }
}
