import BackgroundTasks
import CoreLocation
import Observation
import UserNotifications

/// More places for the weekend picks, near where the person is.
protocol NearbyPlaces: Sendable { func places(near home: Home) async -> [Watched] }

/// The places Discover last found here and kept on the phone: the ones the person has seen, with nothing asked of the
/// network. Only those with a wide view, which are within the drive the person allows, and few, since each needs a forecast.
struct DiscoverPlaces: NearbyPlaces {
    static let most = 6
    var feed: @Sendable () -> Feed.Saved? = { Feed.load() }
    func places(near home: Home) async -> [Watched] {
        guard let feed = feed(), Feed.sameTown(feed, CLLocation(latitude: home.lat, longitude: home.lon)) else { return [] }
        return feed.cards.filter { Feed.wide.contains($0.kind) && home.metres(lat: $0.candidate.latitude, lon: $0.candidate.longitude) <= Radius.two.line }
            .prefix(Self.most).map(Watched.init)
    }
}

/// The phone's notifications. A protocol, so tests can refuse them.
@MainActor protocol Messages: AnyObject {
    /// nil until the person has been asked.
    func allowed() async -> Bool?
    func ask() async -> Bool
    /// The identifiers waiting or already in Notification Centre.
    func present() async -> Set<String>
    func add(_ alert: SkyAlert, zone: TimeZone)
    func remove(_ ids: [String])
}

/// Watches the sky over the places the person chose, and keeps the evening messages in step with the forecast.
///
/// What iOS does not guarantee: background refresh runs when iOS decides, by how often the app is used, the battery and
/// the network; it can be hours late or not run at all, and never runs after the app is swiped away, with Background App
/// Refresh off, or in Low Power Mode. A message that is already scheduled is still delivered then, by an older forecast.
/// So a tapped message is judged again by the newest forecast (`check`). A server check would close this gap.
@MainActor @Observable final class SkyAlerts {
    nonisolated static let task = "app.cursive.sky"
    static var file: URL { URL.applicationSupportDirectory.appending(path: "sky-alerts.json") }

    /// The day of a plan that was called off, at its place: no message offers it again, also where the sky is watched.
    private struct Off: Codable, Equatable { var place: String, day: Date }
    private struct Kept: Codable { var watched: [Watched] = [], alerts: [SkyAlert] = [], home: Home?, sent: [Date]?, near: [Watched]?, trips: [TripWatch.Note]?, off: [Off]? }
    private var kept: Kept { didSet { save() } }
    /// Every watched place, the first watched first, also those waiting for a membership.
    var watched: [Watched] { kept.watched }
    var alerts: [SkyAlert] { kept.alerts }
    /// Notifications are off for Cursive.
    private(set) var refused = false
    /// The message that was tapped, until it is shown.
    var tapped: SkyAlert?

    @ObservationIgnored private let url: URL?
    @ObservationIgnored private let messages: Messages
    @ObservationIgnored private let sky: SkySource?
    @ObservationIgnored private let nearby: NearbyPlaces?
    @ObservationIgnored private let findHome: @MainActor () async -> Home?
    @ObservationIgnored private let travel: @MainActor (Gem, Home) async -> Legs
    /// The plans this person made or joined that are still ahead.
    @ObservationIgnored private let coming: @MainActor () -> [Plan]
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var checked: Date?
    @ObservationIgnored private var pro = false

    /// `file` nil keeps nothing; `sky` nil is the app's own forecast.
    init(file: URL? = SkyAlerts.file, messages: Messages = PhoneMessages(), sky: SkySource? = nil, nearby: NearbyPlaces? = nil,
         home: @escaping @MainActor () async -> Home? = SkyAlerts.here, travel: @escaping @MainActor (Gem, Home) async -> Legs = SkyAlerts.drive,
         coming: @escaping @MainActor () -> [Plan] = { [] }) {
        url = file; self.messages = messages; self.sky = sky; self.nearby = nearby; findHome = home; self.travel = travel; self.coming = coming
        kept = file.flatMap { try? JSONDecoder().decode(Kept.self, from: Data(contentsOf: $0)) } ?? Kept()
        #if DEBUG
        if Dump.taps == nil { tapped = Dump.weekend }
        #endif
    }
    private func save() {
        guard let url else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(kept).write(to: url, options: .atomic)
    }

    // MARK: The switch.

    enum Answer { case on, needsPro, refused }

    func isOn(_ id: String, pro: Bool) -> Bool { FreeTier.active(watched, pro: pro).contains { $0.id == id } }

    func isAllowed() async -> Bool { await messages.allowed() == true }

    /// Asks about notifications once, as there is something to be told of: a plan just made, or a friend's just joined.
    func askOnce() async {
        #if DEBUG
        // UI tests start with switches: iOS's own question would stand over what they tap.
        if messages is PhoneMessages, !Dump.byHand { return }
        #endif
        if await messages.allowed() == nil { refused = await !messages.ask() }
    }

    /// Turns the alerts for a place on. iOS asks about notifications here.
    func watch(_ gem: Gem, pro: Bool) async -> Answer {
        if isOn(gem.id, pro: pro) { return .on }
        guard FreeTier.canWatch(pro: pro, watching: watched.count) else { return .needsPro }
        let allowed = await messages.allowed()
        let yes = if let allowed { allowed } else { await messages.ask() }
        refused = !yes
        guard yes else { return .refused }
        if !watched.contains(where: { $0.id == gem.id }) { kept.watched.append(Watched(gem)) }
        start(pro: pro)
        return .on
    }

    func unwatch(_ id: String, pro: Bool) {
        guard watched.contains(where: { $0.id == id }) else { return }
        self.pro = pro
        kept.watched.removeAll { $0.id == id }
        // At once, also with no network: what was scheduled for it goes; the rest is worked out by the next check.
        settle([:])
        if watched.isEmpty && coming().isEmpty { kept.home = nil; kept.near = nil; Self.cancelRefresh() } else { start(pro: pro) }
    }

    // MARK: The check.

    /// Reads the forecasts and brings the scheduled messages in step. One at a time.
    func refresh(pro: Bool, background: Bool = false) async {
        guard let work = start(pro: pro, background: background) else { return }
        await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
    }
    @discardableResult
    private func start(pro: Bool, background: Bool = false) -> Task<Void, Never>? {
        self.pro = pro
        // With nothing watched, only a member's trip messages need a forecast; without them what waited for a plan goes.
        guard !watched.isEmpty || FreeTier.tripWatch(pro: pro) && !coming().isEmpty else { settleTrips([:], tell: FreeTier.tripWatch(pro: pro)); return nil }
        let before = running
        let work = Task { await before?.value; await check(background: background) }
        running = work
        return work
    }

    /// When the app comes to the front: at most every half hour.
    func refreshIfOld(pro: Bool) async {
        refused = await messages.allowed() == false
        if checked.map({ Clock.now.timeIntervalSince($0) > 1800 }) ?? true || pro != self.pro { await refresh(pro: pro) }
    }

    /// iOS background refresh. The next one is asked for first, so a run cut short does not end the chain; then at most
    /// 20 of the about 30 seconds iOS gives.
    func backgroundRefresh(_ store: Store) async {
        // The host may just have been found to have called the last plan off.
        tripsChanged()
        guard !watched.isEmpty || !coming().isEmpty else { return }
        Self.askForRefresh()
        await store.refresh()
        let pro = store.pro
        await Self.within(20) { await self.refresh(pro: pro, background: true) }
    }

    private func check(background: Bool) async {
        let trips = FreeTier.tripWatch(pro: pro) ? coming() : []
        guard !watched.isEmpty || !trips.isEmpty else { return }
        if !background { Self.askForRefresh() }
        let allowed = await messages.allowed()
        refused = allowed == false
        // Refused: nothing could be shown, so no forecast is fetched.
        guard allowed == true else { settle([:]); settleTrips([:], tell: false); return }
        // In the background the position is the one the app was last open at.
        if !background, let home = await findHome() { kept.home = home }
        if !background, let home = kept.home {
            for p in FreeTier.active(watched, pro: pro) where p.legs(from: home) == nil {
                let legs = await travel(p.gem(from: home), home)
                if legs.driveSeconds != nil, let i = watched.firstIndex(where: { $0.id == p.id }) { kept.watched[i].legs = legs; kept.watched[i].from = home }
            }
        }
        if let nearby, let home = kept.home {
            let found = await nearby.places(near: home), before = kept.near ?? []
            kept.near = found.map { p in var p = p; if let b = before.first(where: { $0.id == p.id }) { p.legs = b.legs; p.from = b.from }; return p }
        }
        let source = sky ?? Sky.live
        var places: [String: (lat: Double, lon: Double)] = [:]
        for p in FreeTier.active(watched, pro: pro) + (kept.near ?? []) { places[p.id] = (p.lat, p.lon) }
        // A week is as far as a forecast reaches.
        // A friend's plan never says where a place is that this phone knows by itself.
        for p in trips where p.moment < Clock.now + 8 * 86_400 {
            if places[p.placeID] == nil || UserDefaults.standard.object(forKey: "host \(p.id)") as? Bool != false { places[p.placeID] = (p.lat, p.lon) }
        }
        let forecasts = await Self.forecasts(places, source)
        // What iOS no longer holds (removed with the app's data, or never accepted) is scheduled again.
        let present = await messages.present()
        kept.alerts.removeAll { $0.send > Clock.now && !present.contains($0.id) }
        for i in (kept.trips ?? []).indices where (kept.trips![i].waiting?.send ?? .distantPast) > Clock.now && !present.contains(TripWatch.id(kept.trips![i].plan)) { kept.trips![i].waiting = nil }
        settle(forecasts)
        // A nearby place's drive is measured only once it is a pick, so its message can say when to leave.
        if !background, let home = kept.home {
            for id in alerts.filter(\.weekend).flatMap(\.picks).map(\.plan.placeID) {
                guard let p = kept.near?.first(where: { $0.id == id }), p.legs(from: home) == nil else { continue }
                let legs = await travel(p.gem(from: home), home)
                if legs.driveSeconds != nil, let i = kept.near?.firstIndex(where: { $0.id == id }) { kept.near?[i].legs = legs; kept.near?[i].from = home }
            }
            settle(forecasts)
        }
        settleTrips(forecasts, tell: FreeTier.tripWatch(pro: pro))
        if !forecasts.isEmpty { checked = Clock.now }
    }

    /// No waiting in here: the places are the ones watched at this moment, whatever was switched while forecasts loaded.
    private func settle(_ forecasts: [String: [SkyHour]]) {
        let zone = TimeZone.current, sent = AlertPlanner.sent(kept.sent ?? [], alerts, now: Clock.now)
        if sent != kept.sent ?? [] { kept.sent = sent }
        // A day that was called off is not in the forecast the messages are made from.
        callOff()
        var forecasts = forecasts
        for o in kept.off ?? [] { forecasts[o.place]?.removeAll { Calendar.current.isDate($0.date, inSameDayAs: o.day) } }
        let c = AlertPlanner.changes(watched: refused ? [] : FreeTier.active(watched, pro: pro), nearby: refused || watched.isEmpty ? [] : kept.near ?? [], forecasts: forecasts,
                                     now: Clock.now, zone: zone, home: kept.home, scheduled: alerts, sent: sent)
        guard c != .init() else { return }
        messages.remove(c.remove)
        for a in c.replace + c.add { messages.add(a, zone: zone) }
        kept.alerts = c.applied(to: alerts)
    }

    // MARK: Trip watch.

    /// A plan was moved, cancelled or left: what waits for it goes at once, with no network. `gone` is one just cancelled
    /// here, which may be too new to have been looked at.
    func tripsChanged(_ gone: Plan? = nil) {
        // The weekend's message, if it named that day, is written again from the picks it has left. Before the first
        // check it is not known which places may be watched, and that check does it.
        if callOff(gone), checked != nil { settle([:]) }
        settleTrips([:], tell: true)
        // Where the person sets off from is kept only for a watched place or a coming plan.
        if watched.isEmpty, coming().isEmpty, kept.home != nil || kept.near != nil { kept.home = nil; kept.near = nil }
    }

    /// A plan that is not coming any more though its time is ahead was called off: its day is remembered, and the evening
    /// message for it goes. A day that is over, or planned again, is forgotten. True when a message was touched.
    @discardableResult
    private func callOff(_ gone: Plan? = nil) -> Bool {
        let plans = coming(), cal = Calendar.current, now = Clock.now
        var off = kept.off ?? []
        func add(_ place: String, _ t: Date) { if !off.contains(where: { $0.place == place && cal.isDate($0.day, inSameDayAs: t) }) { off.append(Off(place: place, day: t)) } }
        if let gone { add(gone.placeID, gone.moment) }
        for n in kept.trips ?? [] where n.moment > now && !plans.contains(where: { $0.id == n.plan }) { if let place = n.place { add(place, n.moment) } }
        off.removeAll { o in o.day < cal.startOfDay(for: now) || plans.contains { $0.placeID == o.place && cal.isDate($0.moment, inSameDayAs: o.day) } }
        if off != kept.off ?? [] { kept.off = off }
        var left = alerts
        for i in left.indices { left[i].picks.removeAll { p in off.contains { $0.place == p.plan.placeID && cal.isDate($0.day, inSameDayAs: p.plan.moment) } } }
        guard left != alerts else { return false }
        // One that has gone still counts as sent.
        kept.sent = AlertPlanner.sent(kept.sent ?? [], alerts, now: now)
        messages.remove(left.filter(\.picks.isEmpty).map(\.id))
        kept.alerts = left.filter { !$0.picks.isEmpty }
        return true
    }

    private func settleTrips(_ forecasts: [String: [SkyHour]], tell: Bool) {
        // Before the notes of plans that are gone go with them.
        callOff()
        let near = (kept.near ?? []).compactMap { p in forecasts[p.id].map { TripWatch.Near(place: p, hours: $0) } }
        let zone = TimeZone.current
        let c = TripWatch.changes(plans: coming(), notes: kept.trips ?? [], forecasts: forecasts, near: near, home: kept.home, now: Clock.now, zone: zone, tell: tell)
        if !c.remove.isEmpty { messages.remove(c.remove) }
        for a in c.add { messages.add(a, zone: zone) }
        if c.notes != kept.trips ?? [] { kept.trips = c.notes }
    }

    /// What the plan's page says: the newest forecast for its hour, and the change, judged against the verdict when it was
    /// planned; for members, what is better.
    func news(_ plan: Plan, pro: Bool) async -> (hour: SkyHour?, change: TripWatch.News?) {
        let source = sky ?? Sky.live
        guard plan.moment > Clock.now, let hours = try? await source.hours(at: CLLocationCoordinate2D(latitude: plan.lat, longitude: plan.lon)) else { return (nil, nil) }
        let note = kept.trips?.first { $0.plan == plan.id && abs($0.moment.timeIntervalSince(plan.moment)) <= 60 }
        let baseline = note.map(\.baseline) ?? plan.chance
        var near: [TripWatch.Near] = []
        if FreeTier.tripWatch(pro: pro), baseline == .good, TripWatch.verdict(plan, hours: hours) == .poor, let places = kept.near {
            let found = await Self.forecasts(Dictionary(places.map { ($0.id, ($0.lat, $0.lon)) }) { a, _ in a }, source)
            near = places.compactMap { p in found[p.id].map { TripWatch.Near(place: p, hours: $0) } }
        }
        return (Sky.hour(near: plan.moment, in: hours), TripWatch.news(plan, baseline: baseline, hours: hours, near: near, home: kept.home, now: Clock.now, calendar: .current))
    }

    private static func forecasts(_ places: [String: (lat: Double, lon: Double)], _ source: SkySource) async -> [String: [SkyHour]] {
        await withTaskGroup(of: (String, [SkyHour]?).self) { group in
            for (id, p) in places { let at = CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon); group.addTask { (id, try? await source.hours(at: at)) } }
            var out: [String: [SkyHour]] = [:]
            for await (id, hours) in group { out[id] = hours }
            return out
        }
    }

    // MARK: A tapped message.

    /// A trip message opens its plan the way an evening's message does.
    func tap(_ id: String) {
        guard let trip = TripWatch.plan(of: id) else { tapped = alerts.first { $0.id == id }; return }
        tapped = coming().first { $0.id == trip }.map { SkyAlert(id: id, send: Clock.now, title: "", body: "", picks: [SkyPick(event: .sunrise, words: "", score: 0, plan: $0)]) }
    }

    /// The plan judged by the newest forecast; itself when there is none.
    func check(_ plan: Plan) async -> Plan {
        guard let hours = try? await (sky ?? Sky.live).hours(at: CLLocationCoordinate2D(latitude: plan.lat, longitude: plan.lon)) else { return plan }
        return plan.checked(hours)
    }

    // MARK: The phone.

    /// Where the phone is, if Cursive may already know: this never asks.
    static func here() async -> Home? {
        guard [.authorizedWhenInUse, .authorizedAlways].contains(Here.manager.authorizationStatus) else { return nil }
        guard let l = await within(10, { await Here.now() }) ?? nil else { return nil }
        return Home(lat: l.coordinate.latitude, lon: l.coordinate.longitude, ground: l.verticalAccuracy > 0 ? l.altitude : 0)
    }
    static func drive(_ gem: Gem, _ home: Home) async -> Legs {
        var legs = await Planner.travel(to: gem, from: CLLocation(latitude: home.lat, longitude: home.lon))
        legs.parkingName = await Planner.parking(for: gem, legs)
        return legs
    }

    @discardableResult
    static func within<T: Sendable>(_ seconds: Double, _ work: @escaping @MainActor () async -> T) async -> T? {
        await withTaskGroup(of: T?.self) { group in
            group.addTask { await work() }
            group.addTask { try? await Task.sleep(for: .seconds(seconds)); return nil }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    /// Asks iOS for the next background check: in four hours, or sooner at 5 pm, so the 7 pm message goes by a late
    /// forecast, or at 7:30 pm, for good news that comes after it. iOS may run it later, or never.
    static func askForRefresh(now: Date = .now) {
        let request = BGAppRefreshTaskRequest(identifier: task)
        request.earliestBeginDate = nextCheck(after: now)
        try? BGTaskScheduler.shared.submit(request)
    }
    static func cancelRefresh() { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: task) }
    static func nextCheck(after now: Date, calendar: Calendar = .current) -> Date {
        let looks = [DateComponents(hour: 17, minute: 0), DateComponents(hour: 19, minute: 30)].compactMap { calendar.nextDate(after: now + 900, matching: $0, matchingPolicy: .nextTime) }
        return ([now + 4 * 3600] + looks).min()!
    }
}

/// iOS's own notifications.
@MainActor final class PhoneMessages: Messages {
    private let center = UNUserNotificationCenter.current()
    #if DEBUG
    private var soon: String?
    #endif

    func allowed() async -> Bool? {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: nil
        case .denied: false
        default: true
        }
    }
    func ask() async -> Bool { (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false }
    func present() async -> Set<String> {
        let waiting = await center.pendingNotificationRequests().map(\.identifier), shown = await center.deliveredNotifications().map(\.request.identifier)
        return Set(waiting + shown)
    }
    func add(_ alert: SkyAlert, zone: TimeZone) {
        let content = UNMutableNotificationContent()
        content.title = alert.title; content.body = alert.body; content.sound = .default
        var cal = Calendar(identifier: .gregorian); cal.timeZone = zone
        var trigger: UNNotificationTrigger = UNCalendarNotificationTrigger(dateMatching: cal.dateComponents([.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: alert.send), repeats: false)
        // Good news after 7 pm goes at once: a calendar time that has passed never comes.
        if alert.send <= Clock.now + 1 { trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false) }
        #if DEBUG
        // -alertsoon 40: the first message is delivered that many seconds from now instead of at 7 pm, to photograph a real one.
        if soon ?? alert.id == alert.id, let i = Dump.args.firstIndex(of: "-alertsoon"), i + 1 < Dump.args.count, let s = Double(Dump.args[i + 1]) { trigger = UNTimeIntervalNotificationTrigger(timeInterval: s, repeats: false); soon = alert.id }
        #endif
        center.add(UNNotificationRequest(identifier: alert.id, content: content, trigger: trigger))
    }
    func remove(_ ids: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: ids); center.removeDeliveredNotifications(withIdentifiers: ids)
    }
}

/// Hears taps, also the one that starts the app: set before launch ends (CursiveApp.init).
final class AlertTaps: NSObject, UNUserNotificationCenterDelegate, Sendable {
    private let tapped: @MainActor @Sendable (String) -> Void
    init(_ tapped: @escaping @MainActor @Sendable (String) -> Void) { self.tapped = tapped }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        let id = response.notification.request.identifier
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier { Task { @MainActor [tapped] in tapped(id) } }
        done()
    }
    /// With the app open a sky message still shows; the others stay quiet there, as before.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        let id = notification.request.identifier
        done(id.hasPrefix("sky-") || id.hasPrefix("weekend-") || id.hasPrefix(TripWatch.prefix) ? [.banner, .list, .sound] : [])
    }
}
