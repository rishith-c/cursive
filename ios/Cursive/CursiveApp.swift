import SwiftData
import SwiftUI
import UserNotifications

@main struct CursiveApp: App {
    @UIApplicationDelegateAdaptor private var held: IconHeld
    @State private var store = Store()
    private let container: ModelContainer
    @State private var tracker: Tracker
    @State private var alerts: SkyAlerts
    private let taps: AlertTaps
    @State private var social: Social
    /// Workouts from before, out of Health.
    @State private var past: HealthImport
    @Environment(\.scenePhase) private var phase

    init() {
        Tongue.speaks = Voice.speaks; Tongue.system = { Measuring.system }
        Kit.bolder = UIAccessibility.isBoldTextEnabled ? 150 : 0
        // A store that cannot open stops the app, as before: going on without it would lose what is recorded next.
        var store: URL?
        #if DEBUG
        if OutingFixture.name != nil && !OutingFixture.real || Dump.places != nil { store = URL.temporaryDirectory.appending(path: "fixture-\(UUID().uuidString).store") }
        // A live fixture in the real store starts clean: an outing a failed test left unfinished would stand in its way.
        // Whoever records has the first run behind them: iOS may open the app again by itself, without these switches.
        if OutingFixture.name != nil && OutingFixture.real { try? FileManager.default.removeItem(at: Tracker.file); UserDefaults.standard.set(true, forKey: FirstRunGate.key) }
        #endif
        let container = try! ModelContainer.cursive(at: store)
        self.container = container
        let tracker = Tracker(container.mainContext, file: store?.appendingPathExtension("outing") ?? Tracker.file, lockScreen: testing ? nil : LockScreen())
        #if DEBUG
        Dump.seed(.success(container))
        OutingFixture.apply(tracker)
        #endif
        _tracker = State(initialValue: tracker); Siri.tracker = tracker
        #if DEBUG
        if Dump.args.contains("-nowatched") {
            try? FileManager.default.removeItem(at: SkyAlerts.file)
            UNUserNotificationCenter.current().removeAllDeliveredNotifications(); UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        }
        #endif
        let idle = testing
        let alerts = SkyAlerts(file: testing ? nil : SkyAlerts.file, nearby: DiscoverPlaces(), coming: { idle ? [] : PlanStore.upcoming(Clock.now).filter { !tracker.finished($0) } })
        _alerts = State(initialValue: alerts)
        _past = State(initialValue: HealthImport(container.mainContext))
        if !testing { Vault.begin(); Task.detached(priority: .background) { Sent.clean() } }
        // Before launch ends, or the tap that starts the app is lost.
        let social = Social()
        _social = State(initialValue: social)
        taps = AlertTaps { id in
            if let plan = id.wholeMatch(of: /(?:chat|invite) (.+)/).flatMap({ UUID(uuidString: String($0.1)) }) { social.tapped = plan } else { alerts.tap(id) }
        }
        if !testing { UNUserNotificationCenter.current().delegate = taps; Links.begin(); Glances.begin(container.mainContext, social, tracker) }
    }

    /// Under unit tests the app stays idle, so the tests own StoreKit and the network. Tests run Debug builds only.
    #if DEBUG
    private let testing = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    #else
    private let testing = false
    #endif
    private var fixture: AnyView? {
        #if DEBUG
        GlanceFixture.page ?? (OutingFixture.name == nil ? nil : AnyView(OutingFixture.screen))
        #else
        nil
        #endif
    }
    var body: some SwiftUI.Scene {
        WindowGroup {
            if testing { Color.clear } else if let fixture { fixture.environment(store).environment(tracker).environment(alerts).environment(social).environment(past).tint(Kit.ink) } else {
                // Reading tracking for every label not set through `kitType` (TOKENS.md: Inter −0.025 em).
                InTongue { Root().modifier(OffersProtection()) }.modifier(OpensFriends()).environment(store).environment(tracker).environment(alerts).environment(social).environment(past).tint(Kit.ink).tracking(TextStyle.text.size * TextStyle.text.tracking).task {
                    #if DEBUG
                    await Dump.runIfAsked()
                    #endif
                    // First what is paid for: nobody waits at the gate for the prices.
                    await store.refresh()
                    await tracker.writeToHealth()
                    await store.load()
                    await past.refresh()
                    await alerts.refreshIfOld(pro: store.pro)
                    await OldBests.find(container)
                }
                // Run out, given back, or paid for on another phone meanwhile: read first, then what hangs on it.
                .onChange(of: phase) { _, now in if now == .active, store.checked { Task { await store.refresh(); await alerts.refreshIfOld(pro: store.pro) } }
                    if now == .active, store.checked { Task { await tracker.writeToHealth() }; Task { await past.refresh() } }
                    if now == .active { Task { await social.refresh() } } else if now == .background, social.signedIn { SkyAlerts.askForRefresh() }
                    if now == .background { Glances.write() }
                }
                .onOpenURL { if let link = Glances.Link($0) { Links.shared.open(link) } }
                // Left or deleted through friends: its waiting message goes.
                .onChange(of: social.plans) { alerts.tripsChanged(); Glances.write() }
                // A finished outing takes its plan's waiting message with it.
                .onChange(of: tracker.live == nil) { alerts.tripsChanged(); Glances.write() }
                .onChange(of: store.pro) { _, pro in Glances.write(); if store.checked { Task { await alerts.refresh(pro: pro) } } }
            }
        }
        .modelContainer(container)
        .backgroundTask(.appRefresh(SkyAlerts.task)) { [alerts, store, social] in await social.tellNew(); await alerts.backgroundRefresh(store); await Glances.write() }
    }
}
