import SwiftUI
import UIKit

/// The looks of Cursive: one light each, worn as the app's icon and as the ground its pages begin with. Six are there from the
/// start. The others come with what somebody has done outside, one with each badge, and stay (Mario, 2026-12-29).
/// Their names are kept on the phone and stand in the names of the icon files: never change one.
enum Theme: String, CaseIterable, Sendable, Identifiable {
    case sky, pearl, midnight, graphite, rose, mint
    case snow, meadow, clay, alpine, tailwind, clouds, tide, dawn, dusk, forest, lake, four, gold, aurora, fire, stars
    var id: String { rawValue }

    /// How it is come by.
    enum Way: Equatable, Sendable {
        case free
        case badge(Badge)
        /// Out after dark. No badge stands for it.
        case dark
    }
    /// Nil: it belongs to a badge this copy of the app does not have, and is not offered.
    var way: Way? {
        switch self {
        case .sky, .pearl, .midnight, .graphite, .rose, .mint: .free
        case .stars: .dark
        default: Badge.allCases.first { Self.of($0) == self }.map(Way.badge)
        }
    }
    /// The look that comes with a badge. Asked by name, so that a badge added later finds its look here.
    static func of(_ badge: Badge) -> Theme? { badges[badge.rawValue] }
    static let badges: [String: Theme] = [
        "firstTracks": .snow, "oneMile": .meadow, "fiveK": .clay, "tenK": .alpine, "tenOnWheels": .tailwind, "highGround": .clouds, "hourOut": .tide, "firstLight": .dawn,
        "lastLight": .dusk, "fivePlaces": .forest, "backAgain": .lake, "allFour": .four, "sevenDays": .gold, "hundredMiles": .aurora, "onFire": .fire,
    ]
    /// Every look there is to have, in the order it is shown.
    static let offered = allCases.filter { $0.way != nil }
    static let free = offered.filter { $0.way == .free }
    static let toEarn = offered.filter { $0.way != .free }

    /// Its icon as the phone knows it. The look the app comes with is no other icon.
    var icon: String? { self == .sky ? nil : "Icon-" + id }
    static func wearing(_ icon: String?) -> Theme? { allCases.first { $0.icon == icon } }
}

/// How a look stands for somebody: open, or how much of it is done.
struct ThemeStand: Equatable, Sendable, Identifiable {
    var theme: Theme
    var open: Bool
    /// From 0 to 1, for a line that fills.
    var part = 0.0
    /// "3 of 5 places". Nil before anything is done for it, and where there is nothing in between.
    var far: String?
    var id: String { theme.id }
}

/// What somebody can wear, and what they do. The icon and the ground are chosen apart. A look once earned stays, whatever
/// becomes of the outing it came with.
@MainActor @Observable final class Wardrobe {
    static let shared: Wardrobe = {
        #if DEBUG
        // Made-up outings (`-outing week`) earn nothing that stays on the phone.
        let made = OutingFixture.name != nil && !OutingFixture.real, passing = UserDefaults(suiteName: "madeUpThemes")
        if made { passing?.removePersistentDomain(forName: "madeUpThemes") }
        let w = Wardrobe(made ? passing ?? .standard : .standard)
        w.asked()
        return w
        #else
        return Wardrobe()
        #endif
    }()

    /// On the Home Screen.
    private(set) var icon: Theme
    /// Under the top of the pages.
    private(set) var background: Theme
    /// By name: one that a later or an earlier copy of the app knows is kept, though this one cannot show it.
    private var earned: Set<String>
    /// Everything is open, to look at it.
    private var all = false

    /// The part of the phone that changes the icon. It says itself, in a window of its own, that it did.
    struct Phone {
        var worn: @MainActor () -> String?
        var put: @MainActor (String?) async throws -> Void
        static let real = Phone(worn: { UIApplication.shared.alternateIconName }) { name in
            guard UIApplication.shared.supportsAlternateIcons else { throw CocoaError(.featureUnsupported) }
            try await UIApplication.shared.setAlternateIconName(name)
        }
    }
    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private let phone: Phone
    enum Key { static let icon = "themeIcon", background = "themeBackground", earned = "themesEarned", told = "themesTold" }

    init(_ store: UserDefaults = .standard, phone: Phone = .real) {
        self.store = store; self.phone = phone
        let have = Set(store.stringArray(forKey: Key.earned) ?? [])
        func worn(_ key: String) -> Theme {
            // One that this copy does not have, or that was never earned: back to the sky.
            store.string(forKey: key).flatMap(Theme.init).flatMap { $0.way == .free || have.contains($0.id) ? $0 : nil } ?? .sky
        }
        earned = have; icon = worn(Key.icon); background = worn(Key.background)
    }

    // MARK: What is open

    func has(_ theme: Theme) -> Bool { all || theme.way == .free || earned.contains(theme.id) }
    /// How many of all looks somebody has.
    var count: Int { Theme.offered.filter(has).count }

    /// Each look and how far it is. What is still to earn comes with the nearest first.
    func stands(_ awards: [Award]) -> [ThemeStand] {
        let some = Theme.offered.map { theme in
            guard !has(theme), case .badge(let badge) = theme.way, let a = awards.first(where: { $0.badge == badge }) else { return ThemeStand(theme: theme, open: has(theme)) }
            return ThemeStand(theme: theme, open: false, part: min(1, max(0, a.amount / badge.target)), far: a.progress)
        }
        return some.filter(\.open) + some.enumerated().filter { !$0.element.open }.sorted { ($1.element.part, $0.offset) < ($0.element.part, $1.offset) }.map(\.element)
    }

    /// How high the sun stands in degrees, at a moment and a place.
    typealias High = (Date, Point) -> Double
    static let sun: High = { Sun.altitude(at: $0, lat: $1.lat, lon: $1.lon) }

    /// Keeps what the outings have earned. Said again after each outing; what is there already stays.
    func take(_ awards: [Award], _ outings: [Effort], sun: High = Wardrobe.sun) {
        var new = Set(awards.filter { $0.earned != nil }.compactMap { Theme.of($0.badge)?.id })
        if !earned.contains(Theme.stars.id), Self.afterDark(outings, sun: sun) != nil { new.insert(Theme.stars.id) }
        guard !new.isSubset(of: earned) else { return }
        earned.formUnion(new)
        store.set(earned.sorted(), forKey: Key.earned)
    }

    /// The first outing that was under way in the dark: with the sun more than six degrees down, when dusk is over and before
    /// dawn begins. One nobody knows the place of does not count.
    static func afterDark(_ outings: [Effort], sun: High = Wardrobe.sun) -> Effort? {
        outings.sorted { $0.start < $1.start }.first { e in
            guard e.counts, let at = e.at else { return false }
            return (stride(from: 0, to: max(0, e.end.timeIntervalSince(e.start)), by: 600).map { e.start + $0 } + [e.end]).contains { sun($0, at) < -6 }
        }
    }

    // MARK: Told once

    /// The looks an outing has just brought, until they were shown. What others brought before is never announced.
    func news(of outing: UUID, _ awards: [Award], _ outings: [Effort], sun: High = Wardrobe.sun) -> [Theme] {
        let told = Set(store.stringArray(forKey: Key.told) ?? [])
        var mine = awards.filter { $0.earned?.outing == outing }.compactMap { Theme.of($0.badge) }
        if Self.afterDark(outings, sun: sun)?.id == outing { mine.append(.stars) }
        return Theme.offered.filter { mine.contains($0) && !told.contains($0.id) }
    }
    func tell(_ some: [Theme]) { store.set(Set(store.stringArray(forKey: Key.told) ?? []).union(some.map(\.id)).sorted(), forKey: Key.told) }

    // MARK: Wearing

    /// Puts an icon on. It counts only once the phone has taken it; if it does not, the one before stays.
    @discardableResult func wear(icon theme: Theme) async -> Bool {
        guard has(theme) else { return false }
        if theme != Theme.wearing(phone.worn()) { do { try await phone.put(theme.icon) } catch { return false } }
        icon = theme; store.set(theme.id, forKey: Key.icon)
        return true
    }
    func wear(background theme: Theme) {
        guard has(theme) else { return }
        background = theme; store.set(theme.id, forKey: Key.background)
    }

    /// When the app opens. About the icon the phone has the last word: a new phone begins with the first one. Only an icon that
    /// the app no longer has is taken off: nobody could put on what they had not earned.
    func settle() async {
        if let theme = Theme.wearing(phone.worn()), theme.way != nil { icon = theme } else { icon = .sky; try? await phone.put(nil) }
        store.set(icon.id, forKey: Key.icon)
    }

    #if DEBUG
    /// `-allthemes`: all of them open. `-wear fire` and `-icon fire`: that ground and that icon, earned or not. A ground is
    /// worn only this once; an icon is the phone's.
    private func asked() {
        all = Dump.args.contains("-allthemes")
        if let ground = UserDefaults.standard.string(forKey: "wear").flatMap(Theme.init) { earned.insert(ground.id); background = ground }
        if let new = UserDefaults.standard.string(forKey: "icon").flatMap(Theme.init) { earned.insert(new.id); Task { await wear(icon: new) } }
    }
    #endif
}

// MARK: Words

extension Theme {
    var name: String {
        switch self {
        case .sky: tr("Sky")
        case .pearl: tr("Pearl")
        case .midnight: tr("Midnight")
        case .graphite: tr("Graphite")
        case .rose: tr("Rose")
        case .mint: tr("Mint")
        case .snow: tr("Snow")
        case .meadow: tr("Meadow")
        case .clay: tr("Clay")
        case .alpine: tr("Alpine")
        case .tailwind: tr("Tailwind")
        case .clouds: tr("Above the clouds")
        case .tide: tr("Low tide")
        case .dawn: tr("First light")
        case .dusk: tr("Last light")
        case .forest: tr("Pine")
        case .lake: tr("Still lake")
        case .four: tr("Four winds")
        case .gold: tr("Gold")
        case .aurora: tr("Northern lights")
        case .fire: tr("On fire")
        case .stars: tr("Starlight")
        }
    }
    /// How it is earned, and the same once it is. Nil for one that is there from the start.
    var rule: (todo: String, done: String)? {
        switch way {
        case .badge(let badge): badge.rule
        case .dark: (tr("Be under way after dark."), tr("You were under way after dark."))
        case .free, nil: nil
        }
    }
}
