import AppIntents
import Foundation

extension Glances {
    /// Where a tap leads: "cursive://week". The widgets write these and the app reads them (`Links`).
    enum Link: Equatable, Hashable, Sendable {
        case home, mornings, places, week, goal, log
        /// The place by its name in our lists, and the light it is for.
        case morning(String, Date)
        case plan(UUID), people(UUID)
        /// A sport's name. Nil: the page where one is chosen.
        case start(String?)

        var url: URL {
            let (host, asks): (String, [(String, String)]) = switch self {
            case .home: ("home", []); case .mornings: ("mornings", []); case .places: ("places", [])
            case .week: ("week", []); case .goal: ("week", [("goal", "1")]); case .log: ("log", [])
            case .morning(let id, let light): ("morning", [("place", id), ("at", "\(Int(light.timeIntervalSince1970))")])
            case .plan(let id): ("plan", [("id", id.uuidString)]); case .people(let id): ("plan", [("id", id.uuidString), ("people", "1")])
            case .start(let sport): ("start", sport.map { [("sport", $0)] } ?? [])
            }
            var c = URLComponents(); c.scheme = "cursive"; c.host = host
            if !asks.isEmpty { c.queryItems = asks.map { URLQueryItem(name: $0.0, value: $0.1) } }
            return c.url ?? URL(string: "cursive://home")!
        }
        /// Nil: not one of ours. Anybody can write a link, so nothing in it is trusted further than its form.
        init?(_ url: URL) {
            guard url.scheme == "cursive", let c = URLComponents(url: url, resolvingAgainstBaseURL: false), let host = c.host else { return nil }
            func ask(_ name: String) -> String? { c.queryItems?.first { $0.name == name }?.value }
            switch host {
            case "home": self = .home
            case "mornings": self = .mornings
            case "places": self = .places
            case "week": self = ask("goal") == nil ? .week : .goal
            case "log": self = .log
            case "morning":
                guard let id = ask("place"), let at = ask("at").flatMap(Double.init), at.isFinite else { self = .mornings; return }
                self = .morning(id, Date(timeIntervalSince1970: at))
            case "plan":
                guard let id = ask("id").flatMap(UUID.init) else { return nil }
                self = ask("people") == nil ? .plan(id) : .people(id)
            case "start": self = .start(ask("sport"))
            default: return nil
            }
        }
    }
    static let sports = ["run", "walk", "hike", "ride"]
    static func sign(_ sport: String) -> String { switch sport { case "walk": "figure.walk"; case "hike": "figure.hiking"; case "ride": "figure.outdoor.cycle"; default: "figure.run" } }
    static func sport(_ sport: String) -> String { switch sport { case "walk": tr("Walk"); case "hike": tr("Hike"); case "ride": tr("Ride"); default: tr("Run") } }
}

extension Glances {
    /// Where a tap on it leads. The buttons and the second places to tap have links of their own.
    static func link(_ kind: Kind, _ note: Snapshot?, at now: Date, sport: String = "run") -> Link {
        switch kind {
        case .morning:
            switch morning(note, at: now) { case .one(let m, _, _): m.id.isEmpty ? .mornings : .morning(m.id, m.light); case .blank(.again): .mornings; case .blank: .home }
        case .plan:
            switch plan(note, at: now) { case .one(let p, _): .plan(p.id); case .blank(.none): .places; case .blank: .home }
        case .week: note?.member == true ? .week : .home
        case .log: note?.member == true ? .log : .home
        case .start: note?.member ?? true ? .start(sport) : .home
        }
    }
}

/// Buttons on a widget and in Control Center. iOS opens the app for them and runs them there, where the app says what they do;
/// in the widgets' own program they do nothing.
@MainActor enum GlanceControl {
    static var open: @MainActor @Sendable (Glances.Link) -> Void = { _ in }
}

struct OpenFromGlance: AppIntent {
    static let title: LocalizedStringResource = "Open Cursive"
    static let isDiscoverable = false
    static let supportedModes: IntentModes = .foreground(.immediate)
    @Parameter(title: "Workout") var to: String
    init() {}
    init(_ link: Glances.Link) { to = link.url.absoluteString }
    @MainActor func perform() async throws -> some IntentResult {
        if let link = URL(string: to).flatMap(Glances.Link.init) { GlanceControl.open(link) }
        return .result()
    }
}
