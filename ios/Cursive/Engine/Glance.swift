import Foundation
import SwiftData
import WidgetKit

// The app's side of the widgets. All that they know is put together here: where somebody is, the name of a friend and what
// came out of Health stay in the app.

extension Glances {
    /// Whether outings brought in from Apple Health count on the widgets. They do not, so nothing of Health is written outside
    /// the app; the day streak there is the one of outings recorded with Cursive.
    nonisolated static let withHealth = false

    /// Where the facts are. Set once, as the app starts; unit tests leave it out, and nothing is written.
    @MainActor private static var app: (outings: ModelContext, social: Social, tracker: Tracker)?
    /// The last look at the sky in this run of the app.
    @MainActor private static var seen: (list: BestMornings.Ranked, at: Date)?

    @MainActor static func begin(_ outings: ModelContext, _ social: Social, _ tracker: Tracker) {
        app = (outings, social, tracker)
        // The Keychain outlives the app. Deleted and put back, the phone can be somebody else's by then.
        let key = "glances"
        if !UserDefaults.standard.bool(forKey: key) { Box.one.clear(); UserDefaults.standard.set(true, forKey: key) }
        #if DEBUG
        // Pictures and tests start from made-up days: those do not go on the Home Screen, where the real ones stand.
        if ProcessInfo.processInfo.arguments.count > 1, !Dump.args.contains("-glances") { app = nil }
        #endif
        // A new look, goal, language or unit is on the Home Screen before the app is left.
        told = chosen
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: nil) { _ in
            Task { @MainActor in if told != chosen { told = chosen; soon() } }
        }
    }

    /// Tells the widgets what is known now: when the app goes to the background, and when one of these things changes. When
    /// nothing did, the widgets are left alone.
    @MainActor static func write() {
        guard let app else { return }
        let now = Clock.now, before = Box.one.read()
        var note = Snapshot(written: now, member: !PayGate.needed || PayGate.paid, language: Tongue.code, look: look, miles: units.miles, fahrenheit: units.fahrenheit)
        // Until somebody looks at the sky again, the last look counts for as long as it is worth showing.
        note.mornings = seen.map { mornings($0.list, at: $0.at, drives: drives($0.list)) } ?? before?.mornings
        note.days = days(outings(app.outings), goal: Cursive.Goal.days(UserDefaults.standard.data(forKey: Cursive.Goal.key)), now: now)
        note.plans = plans(app.social, app.tracker, now)
        if var before { before.written = now; if before == note { return } }
        if Box.one.write(note) { WidgetCenter.shared.reloadAllTimelines(); ControlCenter.shared.reloadAllControls() }
    }

    /// The same for a change from any thread, a moment later: several at once are written once.
    nonisolated static func soon() {
        Task { @MainActor in
            later?.cancel()
            later = Task { try? await Task.sleep(for: .seconds(0.3)); if !Task.isCancelled { write() } }
        }
    }
    @MainActor private static var later: Task<Void, Never>?

    /// A new answer near the person, best first (`Mornings.load`).
    @MainActor static func saw(_ ranked: BestMornings.Ranked, at: Date) { seen = (ranked, at); write() }
    /// The way to each by road, as far as it is known: it comes a little later than the mornings, so it is looked up when written.
    @MainActor private static func drives(_ r: BestMornings.Ranked) -> [String: Double] {
        Dictionary(r.list.prefix(6).compactMap { m in Roads.shared.way(to: m.gem.id).map { (m.gem.id, $0.seconds) } }) { a, _ in a }
    }

    // MARK: What is worn, and the units

    /// What is chosen in the app and counts on the widgets, and what of it they were told.
    @MainActor private static var chosen: [String] { [look, "\(units)", Tongue.code, UserDefaults.standard.data(forKey: Cursive.Goal.key)?.base64EncodedString() ?? ""] }
    @MainActor private static var told: [String] = []
    /// The ground somebody chose for the app.
    private static var look: String { UserDefaults.standard.string(forKey: "themeBackground") ?? "sky" }
    /// As the app says them.
    private static var units: (miles: Bool, fahrenheit: Bool) { (Measuring.units == .miles, Measuring.fahrenheit) }

    // MARK: The mornings

    nonisolated static func mornings(_ r: BestMornings.Ranked, at: Date, drives: [String: Double] = [:]) -> Mornings {
        Mornings(at: at, best: r.poor ? [] : r.list.prefix(6).map { morning($0, drives[$0.gem.id]) }, each: r.each.prefix(12).map { Ahead(day: Day($0.date, $0.gem.zone), light: $0.date, sky: sky($0)) })
    }
    nonisolated private static func morning(_ m: BestMornings.Morning, _ drive: Double?) -> Morning {
        Morning(id: opaque(m.gem.id), place: m.gem.name, short: short(m.gem.name), area: town(m.gem.area), light: m.date, zone: m.gem.zone.identifier, sky: sky(m),
                drive: drive.map { Int(($0 / 60).rounded(.up)) }, photo: photo(m.gem.candidate.photoFile, m.gem.shot))
    }
    nonisolated static func sky(_ m: BestMornings.Morning) -> Sky {
        switch m.sight { case .aboveClouds: .fog; case .colour: .colour; case .clear: .clear; case .none: m.rain == true ? .rain : .cloud }
    }
    /// A place that has no number of its own is called by its coordinates. Those are not written down: a tap then opens the list.
    nonisolated static func opaque(_ id: String) -> String { id.contains("@") ? "" : id }
    /// "Marin County, California": on a widget the first of it says enough.
    nonisolated private static func town(_ area: String?) -> String? { area?.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } }
    /// Only photos of Wikimedia Commons: the widgets have to fetch their own copy, by the address of the file.
    nonisolated private static func photo(_ file: String?, _ shot: Shot?) -> Photo? {
        guard let file, shot == nil || shot?.source == .commons else { return nil }
        let focus = shot?.focus ?? []
        return Photo(from: Photos.thumb(file, width: 960), file: Photos.key(file) + "-960.jpg", top: focus.first, foot: focus.count > 1 ? focus[1] : nil)
    }

    // MARK: The days

    @MainActor private static func outings(_ context: ModelContext) -> [Effort] {
        // Only what is asked for is read: years of workouts out of Health would hold up the way out of the app.
        var ask = Outings.newestFirst
        if !withHealth { ask.predicate = #Predicate { $0.source == "" } }
        return ((try? context.fetch(ask)) ?? []).map(\.effort)
    }
    /// How dark a day is, by the seconds spent moving: under a quarter of an hour, a quarter, half an hour, three quarters, and
    /// from an hour and a quarter on. 0 without an outing. The same steps as in the app's own log (`LogDay.step`).
    nonisolated static let steps = [0.0, 15, 30, 45, 75]
    nonisolated static func step(_ moving: Double) -> Int { moving > 0 ? 1 + (steps.lastIndex { moving >= $0 * 60 } ?? 0) : 0 }

    nonisolated static func days(_ all: [Effort], goal: Int?, now: Date, calendar: Calendar = .current) -> Days {
        let zone = calendar.timeZone, today = Day(now, zone), first = today.moved(-(weeks * 7 + 6)), streak = Cursive.Streak(all, now: now, calendar: calendar)
        var moving: [Day: Double] = [:]
        // As in the streak: one from a clock that was wrong does not count before its day has come.
        for e in all where e.counts && Day(e.start, zone) <= today { moving[Day(e.day(calendar), zone), default: 0] += e.moving }
        // One day past today: an outing from the far side of the world can carry tomorrow's date.
        let steps = (0...first.days(to: today) + 1).map { String(step(moving[first.moved($0)] ?? 0)) }.joined()
        return Days(first: first, steps: steps, row: streak.days, last: moving.keys.max(), until: streak.until.map { Day($0, zone) }, goal: goal)
    }

    // MARK: The plans

    /// The next three: a widget goes on to the next by itself while the app is closed.
    @MainActor private static func plans(_ social: Social, _ tracker: Tracker, _ now: Date) -> [Plan] {
        social.listed(now).filter { now < $0.moment + lasts && !tracker.finished($0) }.prefix(3).map { p in
            let shared = social.plans.first { $0.id == p.id }
            return plan(p, others: shared.map { s in s.plan_members.count { $0.rsvp == .yes && $0.user_id != social.me?.id } } ?? 0)
        }
    }
    nonisolated static func plan(_ p: Cursive.Plan, others: Int) -> Plan {
        Plan(id: p.id, place: p.placeName, short: short(p.placeName), light: p.moment, zone: p.clock.identifier, name: p.momentName, leave: p.leave, drive: p.leave == nil ? nil : p.driveMinutes,
             others: others, photo: photo(p.shot))
    }
    /// A plan keeps the page of its photo, and the page has the file's name.
    nonisolated private static func photo(_ shot: Shot?) -> Photo? {
        guard let shot, shot.source == .commons, let page = shot.page, page.host() == "commons.wikimedia.org", case let name = page.lastPathComponent, name.contains(":"), let file = name.split(separator: ":", maxSplits: 1).last else { return nil }
        return photo(String(file).replacing("_", with: " "), shot)
    }
}
