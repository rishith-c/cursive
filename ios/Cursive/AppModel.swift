import CoreLocation
import CoreMotion
import SwiftUI
import UserNotifications

struct Plan {
    var name: String, header: String
    var metres: Double
    var facts: [(value: String?, label: String)]
    var details: [(String, String)] = []
    var route: Route?
    var others: [Route] = [], otherLines: [(String, String)] = []
    var heights: [Double]?            // feet; only known for the Demo
    var finding = false
    var map: URL?
}

struct Preferences: Codable {
    var units: Units = Locale.current.measurementSystem == .metric ? .kilometres : .miles
    var modes = ["run"]
    var easy = 3 * 1609.344           // metres
    var purpose = Purpose.better
    var onboarded = false
}

@MainActor @Observable final class AppModel {
    enum Screen {
        case onboarding, talk(held: Bool), ask, plan, live, summary(Run, demo: Bool), settings
        var id: String {
            switch self {
            case .onboarding: "onboarding"
            case .talk: "talk"
            case .ask: "ask"
            case .plan: "plan"
            case .live: "live"
            case .summary: "summary"
            case .settings: "settings"
            }
        }
    }
    private(set) var screen: Screen
    private(set) var turns = 0
    var preferences: Preferences { didSet { UserDefaults.standard.set(try? JSONEncoder().encode(preferences), forKey: "preferences") } }
    private(set) var runs: [Run] = []
    private(set) var today = Today()
    private(set) var plan: Plan?
    private(set) var live: LiveRun?
    private(set) var demo: DemoFile?          // set while the Demo is open
    private(set) var request = Request()
    @ObservationIgnored let health = Health()
    @ObservationIgnored let ear = Ear()
    @ObservationIgnored let mouth = Mouth()
    @ObservationIgnored let whereabouts = Whereabouts()
    @ObservationIgnored private let folder = URL.applicationSupportDirectory.appending(path: "runs")

    var units: Units { preferences.units }
    var suggestion: Double { suggest(easy: preferences.easy, for: preferences.purpose, today: today) }
    var run: Mode { Mode.named("run") }

    init() {
        let saved = UserDefaults.standard.data(forKey: "preferences").flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) } ?? Preferences()
        preferences = saved
        screen = saved.onboarded ? .ask : .onboarding
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        runs = files.compactMap { try? JSONDecoder().decode(Run.self, from: Data(contentsOf: $0)) }.sorted { $0.start > $1.start }
    }

    func go(_ next: Screen, burst: Bool = false) {
        Ball.shared.open(burst: burst)
        withAnimation(Ball.sweep.animation) { turns += 1; screen = next }
    }
    func refresh() async { if live == nil, preferences.onboarded { today = await health.today(runs: runs) } }

    // MARK: Runs on this phone

    func save(_ run: Run) {
        try? JSONEncoder().encode(run).write(to: folder.appending(path: "\(run.id).json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        runs.removeAll { $0.id == run.id }
        runs.insert(run, at: 0)
    }
    func delete(_ run: Run) {
        try? FileManager.default.removeItem(at: folder.appending(path: "\(run.id).json"))
        runs.removeAll { $0.id == run.id }
    }

    // MARK: Asking and planning

    /// Facts for the model, and only facts.
    var todayFacts: String {
        var f = ["This week: \(units.distance(today.week, 1)) \(units.long)", "Easy distance: \(units.distance(preferences.easy, 1)) \(units.long)"]
        f.append(today.sleep.map { "Sleep last night: \(Question.spoken(hours: $0))" } ?? "Sleep: not known")
        f.append(today.resting.map { "Resting heart rate: \(Int($0.rounded()))" } ?? "Resting heart rate: not known")
        f.append(today.usualPace.map { "Usual pace: \(units.pace($0)) per \(units == .miles ? "mile" : "kilometre")" } ?? "Usual pace: not known")
        return f.joined(separator: "\n")
    }

    func showPlan(_ request: Request, metres asked: Double? = nil) {
        self.request = request
        let pace = today.usualPace ?? assumedPace
        let metres = asked ?? request.metres ?? request.minutes.map { $0 * 60 / pace } ?? suggestion
        plan = plan(metres: metres, route: nil, finding: true)
        go(.plan)
        Task {
            guard let home = await whereabouts.here() else {
                plan = plan(metres: metres, route: nil, finding: false)
                plan?.details = [(whereabouts.allowed ? "No location yet" : "Location is off", whereabouts.allowed ? "Try outside for a route" : "Turn it on in Settings for a route")]
                return
            }
            var place: (name: String, point: Point)?
            if let words = request.place ?? request.scenery.map({ $0 == "view" ? "scenic viewpoint" : $0 == "peak" ? "mountain peak" : $0 }) {
                place = await Routes.find(words, near: home, within: max(3000, metres))
            }
            let found = await Routes.loops(from: home, metres: metres, by: place?.point)
            guard case .plan = screen, demo == nil else { return }
            guard var first = found.first else {
                plan = plan(metres: metres, route: nil, finding: false)
                plan?.details = [("No route found", "Apple Maps gave no walking route from here")]
                return
            }
            if let place { first.name = place.name }
            plan = plan(metres: metres, route: first, finding: false, others: Array(found.dropFirst()))
            if today.usualPace == nil { plan?.details.append(("Minutes", "at \(units.pace(assumedPace)) /\(units.short) until I know your pace")) }
            if request.place != nil || request.scenery != nil, place == nil { plan?.details.append(("Not found near here", request.place ?? request.scenery!)) }
            let facts = todayFacts + "\nRoute: \(units.distance(first.metres, 1)) \(units.long)"
            let why = await Assistant.sentence("Why does this run suit me today?", facts: facts, otherwise: today.tired ? "Keep it easy, you are short of rest." : "")
            if !why.isEmpty, case .plan = screen { plan?.details.append((why, "")) }
        }
    }

    private func plan(metres: Double, route: Route?, finding: Bool, others: [Route] = []) -> Plan {
        let d = route?.metres ?? metres, seconds = d * (today.usualPace ?? assumedPace)
        var p = Plan(name: route?.name ?? (finding ? "Finding\nroutes" : "Open\nrun"), header: "From here", metres: d, facts: [
            (units.distance(d, 1), units.long.capitalized), (String(Int((seconds / 60).rounded())), "Minutes"),
            (route.map { String($0.turns.count) }, route == nil ? "No route" : "Turns"), (hour(.now + seconds), "Finish")])
        p.route = route; p.others = others; p.finding = finding
        if route != nil {
            if abs(d - metres) > metres * 0.05 { p.details.append(("You asked for \(units.distance(metres, 1))", "This is the nearest I found")) }
            p.details.append(("Climb", "Apple Maps does not say. I measure it as you go"))
        }
        return p
    }
    func choose(_ i: Int) {
        guard let p = plan, let current = p.route else { return }
        var others = p.others
        let chosen = others[i]
        others[i] = current
        plan = plan(metres: chosen.metres, route: chosen, finding: false, others: others)
    }

    // MARK: Running

    func startRun() {
        guard let plan else { return }
        let live = LiveRun(name: plan.name.replacing("\n", with: " "), target: plan.metres, route: plan.route, units: units, demo: demo)
        live.say = { [mouth] in mouth.say($0) }
        live.keep = { [weak self] in self?.save($0) }
        live.begin(health: health)
        self.live = live
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        go(.live, burst: true)
    }
    func finishRun() {
        guard let live else { return }
        let run = live.finish(), wasDemo = demo != nil
        if !wasDemo { save(run) }
        self.live = nil
        go(.summary(run, demo: wasDemo))
        if !wasDemo { Task { await refresh() } }
    }

    /// Something said during a run.
    func hear(_ words: String) async {
        guard let live else { return }
        let per = units == .miles ? "mile" : "kilometre", pace = live.pace.map { "You are at \(units.pace($0)) per \(per)." } ?? ""
        switch Command(parsing: words) {
        case .status: mouth.say(await Assistant.sentence(words, facts: live.facts, otherwise: live.summary))
        case .home: mouth.say(await live.goHome() ? "Okay. Follow the turns back to where you started." : demo == nil ? "I can't find a way back right now." : "This is a demo, so there is no way home to show.")
        case .slower: mouth.say("Okay, ease off a little. \(pace)")
        case .faster: mouth.say("Okay, pick it up a little. \(pace)")
        case .pause: if !live.paused { live.toggle() }; mouth.say("Paused.")
        case .resume: if live.paused { live.toggle() }; mouth.say("Off you go.")
        case .finish: if !live.paused { live.toggle() }; mouth.say("Paused. Press Finish to end your run.")
        case nil: mouth.say(await Assistant.sentence(words, facts: live.facts, otherwise: "I can tell you how you are doing, take you home, or pause."))
        }
    }

    // MARK: Demo

    func openDemo() {
        let d: DemoFile = bundled("run")
        demo = d
        go(.ask)
    }
    func closeDemo() { demo = nil; plan = nil; go(.ask) }
    func showDemoPlan() {
        guard let d = demo else { return }
        let run = d.run, metres = run.metres, minutes = Int((units.metres == 1000 ? metres / 1609.344 : metres / units.metres) * d.plannedPace / 60 + 0.5)
        let slopes = zip(d.samples, d.samples.dropFirst()).map { ($1[0] - $0[0]) / (5280 * d.milesPerSample) * 100 }
        let steep = slopes.max() ?? 0, at = Double((slopes.firstIndex(of: steep) ?? 0) + 1) * d.milesPerSample * 1609.344
        var p = Plan(name: d.route.replacing(" ", with: "\n"), header: d.park, metres: metres, facts: [
            (units.distance(metres, 1), units.long.capitalized), (String(minutes), "Minutes"), (String(units.height(run.climb ?? 0)), "Climb · \(units.climb)"),
            (clock(Double(d.startMinutes + minutes)), "Finish")])
        p.details = [("\(d.forecast.now)–\(d.forecast.end)°F", "\(d.surface.split(separator: ",")[0]) · \(d.shadePercent)% shade"),
                     ("Steepest grade", String(format: "%.1f%%", steep) + " at \(units.distance(at, 1)) \(units.short)"),
                     ("Water at \(d.water.lowercased())", "Restrooms \(d.restrooms.replacing(" and mile ", with: " + ")) mi")]
        p.otherLines = d.alternates.map { ($0.name, "\($0.miles) mi · \($0.minutes) min · \($0.climb) ft up") }
        p.heights = d.samples.map { $0[0] }
        p.map = URL(string: "https://maps.apple.com/?q=" + "\(d.park), \(d.city)".addingPercentEncoding(withAllowedCharacters: .alphanumerics)!)
        plan = p
        go(.plan)
    }

    func hour(_ date: Date) -> String { date.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()) }
}

// MARK: Permissions

/// Where you are, asked for only when it is needed.
@MainActor final class Whereabouts: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: CheckedContinuation<Void, Never>?
    override init() { super.init(); manager.delegate = self }
    var allowed: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) }

    func ask() async {
        guard manager.authorizationStatus == .notDetermined, waiting == nil else { return }
        await withCheckedContinuation { waiting = $0; manager.requestWhenInUseAuthorization() }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        MainActor.assumeIsolated {
            if manager.authorizationStatus != .notDetermined { waiting?.resume(); waiting = nil }
        }
    }
    /// One good reading, or nil after 10 seconds.
    func here() async -> Point? {
        guard allowed else { return nil }
        return await withTaskGroup(of: Point?.self) { group in
            group.addTask {
                do {
                    for try await u in CLLocationUpdate.liveUpdates(.fitness) {
                        if let l = u.location, l.horizontalAccuracy >= 0, l.horizontalAccuracy < 100 { return Point(l.coordinate) }
                    }
                } catch {}
                return nil
            }
            group.addTask { try? await Task.sleep(for: .seconds(10)); return nil }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}

enum Permissions {
    /// Reading the step counter once makes iOS show its Motion question. The reading can come back before the answer does.
    static func motion() async {
        guard CMPedometer.isStepCountingAvailable() else { return }
        let pedometer = CMPedometer()
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            pedometer.queryPedometerData(from: .now - 60, to: .now) { @Sendable _, _ in c.resume() }
        }
        while CMPedometer.authorizationStatus() == .notDetermined { try? await Task.sleep(for: .milliseconds(150)) }
    }
    static func notifications() async { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
}
