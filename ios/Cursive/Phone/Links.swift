import SwiftUI

/// What was tapped on a widget or in Control Center and is not open yet ("cursive://week", `Glances.Link`). `KeepsRecording`
/// opens it over whatever is up. A page that would rather show it in its own place reads `asked` and calls `take()`.
@MainActor @Observable final class Links {
    static let shared = Links()
    private(set) var asked: Glances.Link?
    private var at = Date.distantPast
    /// A tap from before the way in or the door opened is minutes old, and nobody waits for it any more.
    private static let patience: TimeInterval = 60

    /// The buttons of the widgets say it here. Set before launch ends, or the tap that starts the app is lost.
    static func begin() { GlanceControl.open = { shared.open($0) } }

    func open(_ link: Glances.Link) {
        // The same way as from Siri and the Action button: over an outing under way, that one opens.
        if case .start(let sport?) = link, let kind = OutingKind(rawValue: sport) { Asked.shared.workout = Workout(kind: kind); return }
        at = .now; asked = link
    }
    /// The tap, once: whoever takes it opens it.
    func take() -> Glances.Link? {
        defer { asked = nil }
        return Date.now.timeIntervalSince(at) < Self.patience ? asked : nil
    }
}

/// The page a widget leads to, over whatever is up. Back from it is where one was.
struct LinkedPage: View {
    var link: Glances.Link
    @State private var finder = Finder()
    /// The morning that was tapped, once it is found among those of the last answer. Without it the page is the list of them.
    @State private var place: Finder.Opening?
    @Environment(Social.self) private var social
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            switch link {
            case .week, .goal, .log: WeekPage()
            case .plan(let id), .people(let id):
                if let plan = social.listed().first(where: { $0.id == id }) { PlanView(plan: plan, finder: finder) { dismiss() } } else { mornings }
            default:
                if let place { PlaceView(gem: place.gem, sky: place.sky, aim: place.aim, finder: finder) } else { mornings }
            }
        }
    }
    private var mornings: some View {
        BestMorningsPage(finder: finder)
            .onChange(of: finder.mornings.state, initial: true) { if place == nil { place = Self.opening(link, in: finder.mornings.state) } }
            .task { await finder.mornings.refresh() }
    }
    /// The place with the morning it was tapped for. A newer answer can have the sun come a minute sooner.
    static func opening(_ link: Glances.Link, in state: Mornings.State) -> Finder.Opening? {
        guard case .morning(let id, let light) = link, case .found(let ranked, let centre, _) = state,
              let m = (ranked.list + ranked.all + ranked.each).first(where: { $0.gem.id == id && abs($0.date.timeIntervalSince(light)) < 3_600 }) else { return nil }
        return .init(gem: centre.placed(m.gem), aim: centre.aim(m), sky: centre.call(m))
    }
}
