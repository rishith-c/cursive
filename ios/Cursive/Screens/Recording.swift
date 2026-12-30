import SwiftUI

extension EnvironmentValues {
    /// Begins a workout from here: its countdown opens over whatever page is up. While one is recorded it opens that one.
    @Entry var begin: (Workout) -> Void = { _ in }
    /// Opens the page a workout is set up on, over whatever is up.
    @Entry var setUp: () -> Void = {}
    /// Back from the count of three to the page the workout was set up on, where it came from there.
    @Entry var setUpAgain: (() -> Void)? = nil
}

/// From setting a workout up to doing it, in one cover: pressed Start, the page turns into the count of three.
private struct WorkoutFlow: View {
    @State private var workout: Workout?
    var body: some View {
        ZStack {
            Kit.paper.ignoresSafeArea()
            if let workout { NavigationStack { WorkoutView(workout: workout) }.environment(\.setUpAgain) { withAnimation(.easeOut(duration: 0.24)) { self.workout = nil } }.transition(.opacity) } else { WorkoutsHome().transition(.opacity) }
        }
        .environment(\.begin) { w in withAnimation(.easeOut(duration: 0.24)) { workout = w } }
    }
}

/// Around the whole app: where a workout opens, the way back to an outing being recorded after its screen was left, the
/// offer to resume or save one the app was closed in the middle of, and once the way to the iPhone's lock for whoever had
/// Cursive's own.
struct KeepsRecording: ViewModifier {
    @Environment(Tracker.self) private var tracker
    @Environment(\.goHome) private var goHome
    @Environment(SkyAlerts.self) private var alerts
    @Environment(Social.self) private var social
    @State private var open: Opened?
    /// The offer to resume or save, and whether it may be made: not while anything else is open or wants to.
    @State private var asks = false
    /// The way to the iPhone's lock, and whether it may be shown: never over anything, nor in the way of an outing.
    @State private var locks = false
    private var free: Bool { tracker.live == nil && tracker.counting == nil && tracker.unfinished == nil && alerts.tapped == nil && Asked.shared.workout == nil && !tracker.offers && !covered }
    private var may: Bool { tracker.unfinished != nil && !tracker.resumeWhenOpen && open == nil && message == nil && social.code == nil }
    /// Held back while the offer has its turn. What closes meanwhile says so when it is gone: that is not about what opens next.
    private func after<T>(_ b: Binding<T?>) -> Binding<T?> { Binding { tracker.offers ? nil : b.wrappedValue } set: { if $0 != nil || !tracker.offers { b.wrappedValue = $0 } } }
    private enum Opened: Identifiable {
        /// Each start is one of its own: under the same id the page of the last one would stay, and nothing would begin.
        case live(LiveRun), workout(Workout, UUID), setUp, looks, page(Glances.Link)
        var id: String {
            switch self {
            case .live(let run): run.id.uuidString; case .workout(_, let id): id.uuidString
            case .setUp: "setUp"; case .looks: "looks"; case .page(let link): link.url.absoluteString
            }
        }
    }
    /// A place by its own name, a workout by its name in the language of now.
    private static func name(_ name: String, _ plan: Plan?) -> String { plan == nil ? Tongue.known(name) : name }
    private func show(_ run: LiveRun?) { if let run { open = .live(run) } }
    private func begin(_ w: Workout) { if let run = tracker.live { show(run) } else { open = .workout(w, UUID()) } }
    /// Something is open over the pages, or about to be: a sheet, a page that covers them or a question.
    private var covered: Bool { open != nil || message != nil || social.code != nil || Self.presents }
    private static var presents: Bool { UIApplication.shared.connectedScenes.contains { ($0 as? UIWindowScene)?.keyWindow?.rootViewController?.presentedViewController != nil } }
    /// Closes it. What opens next waits until it is gone: iOS shows one thing at a time and drops what comes too early.
    private func clear() {
        // A sheet of a page goes with its page.
        if open == nil, message == nil, social.code == nil, !asks, !locks { goHome(.home) }
        tracker.offers = true; open = nil; message = nil; social.code = nil; locks = false
        Task {
            // As long as it takes, on a slow phone too.
            for _ in 0..<40 { try? await Task.sleep(for: .seconds(0.1)); if !Self.presents { break } }
            try? await Task.sleep(for: .seconds(0.15)); tracker.offers = false
        }
    }
    /// Asked for with Siri, Shortcuts or the Action button. Something being recorded or counted down comes first. A start
    /// page left open closes for it, and once that is gone (`watched`) this is called again.
    private func asked() {
        guard let w = Asked.shared.workout else { return }
        let paid = !PayGate.needed || PayGate.paid
        if paid, tracker.watched, tracker.live == nil, tracker.counting == nil { message = nil; open = nil; goHome(.home); return }
        Asked.shared.workout = nil
        guard paid, !tracker.watched else { return }
        if covered { clear() }
        begin(w)
    }
    private func setUp() { if let run = tracker.live { show(run) } else { open = .setUp } }
    /// Asked for by holding the app's icon. What is open closes for it, except an outing on its own page and one that is
    /// counted down. Searching and the mornings are pages of Home, which opens them once it is there.
    private func held() {
        guard let what = QuickAction.pressed else { return }
        QuickAction.pressed = nil
        // In for a friend's plan and not paid: Plans shows the prices.
        guard !PayGate.needed || PayGate.paid else { QuickAction.asked = what; return }
        guard tracker.live == nil || !tracker.watched, tracker.counting == nil else { return }
        if covered { clear() }
        switch what {
        case .workout: setUp()
        case .icon: open = .looks
        case .search, .mornings:
            goHome(.home)
            Task {
                // A page pushed while another closes, or as the app starts, never comes.
                for _ in 0..<40 { try? await Task.sleep(for: .seconds(0.1)); if !Self.presents { break } }
                try? await Task.sleep(for: .seconds(0.4)); QuickAction.asked = what
            }
        }
    }
    /// Tapped on a widget. What is being recorded or counted down comes first; anything else that is open closes for it.
    private func linked() {
        guard Links.shared.asked != nil, let link = Links.shared.take(), !PayGate.needed || PayGate.paid, tracker.live == nil, tracker.counting == nil else { return }
        if covered { clear() }
        switch link { case .home, .places: goHome(.home); case .start: open = .setUp; default: open = .page(link) }
    }
    /// A tapped sky message.
    @State private var message: SkyAlert?

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            if let live = tracker.live, !tracker.watched {
                Button { show(live) } label: {
                    HStack(spacing: Spacing.x8) {
                        Circle().fill(live.paused ? Kit.muted : Kit.accent).frame(width: 10, height: 10)
                        Text(Self.name(live.name, live.plan)).kitType(.secondary, 650)
                        Text(live.distance > 0 ? "\(Say.distance(live.distance)) · \(clock(live.shownSeconds))" : clock(live.shownSeconds)).kitType(.secondary).monospacedDigit()
                    }
                    .foregroundStyle(Kit.ink).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, Kit.margin)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
                    .accessibilityElement(children: .ignore).accessibilityLabel(tr("Recording \(Self.name(live.name, live.plan)). Open")).accessibilityAddTraits(.isButton)
                }
                .buttonStyle(.plain).background(Kit.paper, ignoresSafeAreaEdges: .top).accessibilityIdentifier("recording")
            }
            content.environment(\.begin, begin).environment(\.setUp, setUp)
        }
            .fullScreenCover(item: after($open)) { what in
                Group {
                    switch what {
                    case .live(let run): NavigationStack { if let plan = run.plan { TrackingView(plan: plan) } else { WorkoutView() } }
                    case .workout(let w, _): NavigationStack { WorkoutView(workout: w) }
                    case .setUp: WorkoutFlow()
                    case .looks: NavigationStack { ThemesPage(closes: true) }.environment(\.setUp, setUp)
                    case .page(let link): LinkedPage(link: link)
                    }
                }
                .environment(\.goHome) { open = nil; goHome($0) }
            }
            .fullScreenCover(item: after($message)) { m in
                NavigationStack { SkyMessage(alert: m) }.environment(\.goHome) { message = nil; goHome($0) }
            }
            #if DEBUG
            .onAppear { if let i = Dump.args.firstIndex(of: "-tab"), i + 1 < Dump.args.count, Dump.args[i + 1] == "Workouts" { open = .setUp } }
            .task { if let wait = Dump.taps { try? await Task.sleep(for: .seconds(wait)); alerts.tapped = Dump.weekend } }
            .task { for wait in Dump.asks { try? await Task.sleep(for: .seconds(wait)); Asked.shared.workout = Workout(kind: .run) } }
            #endif
            // Also when the tap started the app. Whatever page or sheet was open closes first, so nothing holds it back; only
            // what is being recorded or counted down stays.
            .task(id: alerts.tapped?.id) {
                guard let m = alerts.tapped else { return }
                if !m.weekend, TripWatch.plan(of: m.id) == nil, let plan = m.picks.first?.plan, PlanStore.kept(for: plan) == nil { PlanStore.save(plan) }
                if tracker.live == nil, tracker.counting == nil, covered { clear() }
                message = nil; goHome(.plans); message = m; alerts.tapped = nil
            }
            // A friend's message or invitation that was tapped: Plans opens its page, under whatever is open.
            .onChange(of: social.tapped, initial: true) { if social.tapped != nil, tracker.live == nil, tracker.counting == nil, covered { clear() } }
            .onChange(of: Asked.shared.workout, initial: true) { asked() }
            .onChange(of: tracker.watched) { asked() }
            .onChange(of: QuickAction.pressed, initial: true) { held() }
            .onChange(of: Links.shared.asked, initial: true) { linked() }
            // A tap on the Lock Screen card.
            .onOpenURL { url in if url.host() != "join", FriendLink.handle(in: url) == nil, let live = tracker.live, !tracker.watched { show(live) } }
            .onChange(of: tracker.resumed?.id, initial: true) { if let run = tracker.resumed { tracker.resumed = nil; if !tracker.watched { show(run) } } }
            .task(id: may) {
                if may {
                    try? await Task.sleep(for: .seconds(0.4))
                    if !Task.isCancelled { tracker.offers = true; asks = true }
                } else if tracker.offers {
                    asks = false
                    try? await Task.sleep(for: .seconds(0.5))
                    if !Task.isCancelled { tracker.offers = false }
                }
            }
            // The app gave way to the door: nobody else would end the turn.
            .onDisappear { tracker.offers = false }
            // After whatever a start opens by itself. With no quiet moment now, the next start tries again.
            .task {
                guard FormerLock.wasOn() else { return }
                for _ in 0..<30 {
                    try? await Task.sleep(for: .seconds(1))
                    if Task.isCancelled { return }
                    if free { locks = true; return }
                }
            }
            .kitSheet(isPresented: $locks) { FaceIDPage(had: true).onAppear { FormerLock.told() } }
            .alert(tr("Unfinished outing"), isPresented: $asks, presenting: tracker.unfinished) { _ in
                // Its own page may open at once: the offer goes by being answered.
                Button(tr("Resume")) { tracker.resumeUnfinished(); tracker.offers = false; show(tracker.live) }
                Button(tr("Save")) { tracker.saveUnfinished() }
            } message: { u in
                let run = u.run
                Text(tr("\(Self.name(u.name, u.plan)), \(Say.distance(run.metres)), started \(run.start.formatted(date: .abbreviated, time: .shortened)). Cursive closed before you finished it."))
            }
    }
}
