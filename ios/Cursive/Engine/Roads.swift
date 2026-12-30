import CoreLocation
import Foundation
import MapKit
import Observation

/// How far the person is ready to drive. Home, the best mornings, the widget and the messages all look within it.
struct Radius: Hashable, Codable, Sendable, Identifiable {
    var minutes: Int
    static let half = Radius(minutes: 30), hour = Radius(minutes: 60), two = Radius(minutes: 120)
    static let all = [half, hour, two]
    static let key = "driveRadius"
    static var chosen: Radius {
        get { all.first { $0.minutes == UserDefaults.standard.integer(forKey: key) } ?? .hour }
        set { UserDefaults.standard.set(newValue.minutes, forKey: key) }
    }
    var id: Int { minutes }
    var seconds: Double { Double(minutes) * 60 }
    /// No road is shorter than the straight line: past this many metres nothing can be within the drive.
    var line: Double { Double(minutes) * 1_400 }
    var wider: Radius? { Self.all.first { $0.minutes > minutes } }
    /// "30 min", "1 h".
    var words: String { Roads.time(seconds) }
}

/// The real way to a place by road, from where the person is: what every row says. It is never guessed from the straight
/// line; until Apple Maps has answered, a row says nothing.
@MainActor @Observable final class Roads {
    static let shared = Roads()

    struct Way: Codable, Hashable, Sendable {
        /// The driven part only: Apple's way to a summit ends on foot.
        var seconds: Double, metres: Double
        /// What is left to walk from where the road ends, in metres.
        var walk = 0.0
        /// Where it was measured from, and when.
        var lat: Double, lon: Double, at: Date
        /// Where the road was asked to: a park's entrance, which is not its middle.
        var toLat: Double? = nil, toLon: Double? = nil
        /// Good for a person who stands here: they moved less than a twentieth of the way, and 150 metres are nothing.
        func fits(_ here: CLLocation) -> Bool { here.distance(from: CLLocation(latitude: lat, longitude: lon)) <= max(150, metres * 0.05) }
    }
    enum Answer: Sendable { case way(Way), none, wait }

    /// Where the person is, or the address they gave: every way starts here.
    private(set) var here: CLLocation?
    private(set) var ways: [String: Way] = [:]
    /// Places no road leads to, as Apple Maps says.
    private(set) var apart: Set<String> = []
    @ObservationIgnored private var asking: [String: Task<Void, Never>] = [:]
    /// Apple Maps answers about fifty such questions a minute: after that nothing is asked until then.
    @ObservationIgnored private var until = Date.distantPast
    @ObservationIgnored private var free = 8
    @ObservationIgnored private var waiting: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private let file: URL?
    @ObservationIgnored private let find: @MainActor (Gem, CLLocation) async -> Answer?

    init(file: URL? = URL.cachesDirectory.appending(path: "roads.json"), find: @escaping @MainActor (Gem, CLLocation) async -> Answer? = Roads.apple) {
        self.file = file; self.find = find
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-fresh") { return }
        #endif
        guard let file, let data = try? Data(contentsOf: file), let kept = try? JSONDecoder().decode([String: Way].self, from: data) else { return }
        ways = kept.filter { $0.value.at > .now - 30 * 86_400 }
    }

    /// The person is here now. What was measured from elsewhere is not said any more.
    func stand(at l: CLLocation) { if here.map({ $0.distance(from: l) > 20 }) ?? true { here = l } }

    /// Where it was driven to, wherever it was measured from.
    func entrance(of id: String) -> CLLocation? { ways[id].flatMap { w in w.toLat.flatMap { lat in w.toLon.map { CLLocation(latitude: lat, longitude: $0) } } } }

    func way(to id: String) -> Way? { here.flatMap { h in ways[id].flatMap { $0.fits(h) ? $0 : nil } } }

    /// "28 min · 21 mi"; empty until it is known.
    func say(_ gem: Gem) -> String {
        if let w = way(to: gem.id) { return Self.say(w.seconds, w.metres) }
        // An island, or another continent: only the straight line can be said, and then as one.
        return apart.contains(gem.id) && gem.candidate.metres > 0 ? tr("\(gem.distance) away") : ""
    }
    nonisolated static func say(_ seconds: Double, _ metres: Double) -> String { time(seconds) + " · " + Gem.distance(metres) }
    /// "28 min", "1 h", "1 h 5 min": to the next five minutes past an hour, since no one knows it better.
    nonisolated static func time(_ seconds: Double) -> String {
        var m = max(1, Int((seconds / 60).rounded()))
        if m > 60 { m = Int((Double(m) / 5).rounded()) * 5 }
        return m < 60 ? tr("\(m) min") : m % 60 == 0 ? tr("\(String(m / 60)) h") : tr("\(m / 60) h \(m % 60) min")
    }

    /// Measures the ways that are not known from here yet, eight at a time. `within`: how long to wait for them; the rest go
    /// on. Once Apple Maps asks for a pause, nobody waits for it.
    func measure(_ gems: [Gem], from here: CLLocation, within seconds: Double? = nil) async {
        stand(at: here)
        let jobs = gems.filter { way(to: $0.id) == nil && !apart.contains($0.id) }.map { ask($0, from: here) }
        guard !jobs.isEmpty else { return }
        var done = false
        let all = Task { for j in jobs { await j.value }; keep(); done = true }
        guard let seconds else { return await all.value }
        let end = Date.now + seconds
        while !done, .now < end, until < .now { try? await Task.sleep(for: .milliseconds(50)); if Task.isCancelled { return } }
    }
    /// The same from where the person is known to be, for a row that comes up by itself.
    func measure(_ gem: Gem) async { if let here = here ?? Here.known { await measure([gem], from: here) } }

    private func ask(_ gem: Gem, from here: CLLocation) -> Task<Void, Never> {
        let key = gem.id + " \(Int(here.coordinate.latitude * 2_000)) \(Int(here.coordinate.longitude * 2_000))"
        if let running = asking[key] { return running }
        let t = Task {
            await enter()
            for _ in 0..<3 {
                let wait = until.timeIntervalSinceNow
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                switch await find(gem, here) {
                case .way(let w): ways[gem.id] = w
                case .none?: apart.insert(gem.id)
                case .wait: until = .now + 20; continue
                // No answer, which is no answer: once more, a moment later.
                case nil: try? await Task.sleep(for: .seconds(1.5)); continue
                }
                break
            }
            leave(); asking[key] = nil
        }
        asking[key] = t
        return t
    }
    private func enter() async { if free > 0 { free -= 1 } else { await withCheckedContinuation { waiting.append($0) } } }
    private func leave() { if waiting.isEmpty { free += 1 } else { waiting.removeFirst().resume() } }

    /// The coming Sunday at eight: the way as it is without a rush hour and with every gate open, so that a place is not
    /// near at noon and far at five. A place's own page measures for the hour you go.
    static var calm: Date { Calendar.current.nextDate(after: .now, matching: DateComponents(hour: 8, weekday: 1), matchingPolicy: .nextTime) ?? .now }

    /// As Apple Maps drives there. Nil: it did not answer.
    static func apple(_ gem: Gem, from here: CLLocation) async -> Answer? {
        #if DEBUG
        // Pictures and tests on the fixed places ask nobody: a drive of 1.35 times the line, a minute a kilometre.
        if PlacesAPI.fixture != nil {
            let m = CLLocation(latitude: gem.candidate.latitude, longitude: gem.candidate.longitude).distance(from: here) * 1.35
            return .way(Way(seconds: (6 + m / 1_000) * 60, metres: m, lat: here.coordinate.latitude, lon: here.coordinate.longitude, at: .now))
        }
        #endif
        let r = MKDirections.Request()
        let end = await Entrance.of(gem)
        r.source = MKMapItem(location: here, address: nil); r.destination = MKMapItem(location: end, address: nil)
        r.transportType = .automobile; r.departureDate = calm
        do {
            guard let route = try await MKDirections(request: r).calculate().routes.first else { return Answer.none }
            let feet = route.steps.filter { $0.transportType == .walking }.map(\.distance).reduce(0, +)
            return .way(Way(seconds: feet > 0 ? Planner.driven(whole: route.expectedTravelTime, onFoot: feet) : route.expectedTravelTime, metres: max(0, route.distance - feet), walk: feet,
                            lat: here.coordinate.latitude, lon: here.coordinate.longitude, at: .now, toLat: end.coordinate.latitude, toLon: end.coordinate.longitude))
        }
        catch let e as MKError where e.code == .loadingThrottled { return .wait }
        catch let e as MKError where e.code == .directionsNotFound { return Answer.none }
        // To a summit no road comes near, Apple Maps answers with a fault of its own; asked for the time alone it says why.
        catch let e as MKError where e.code == .serverFailure {
            do { _ = try await MKDirections(request: r).calculateETA(); return nil }
            catch let e as MKError where [.directionsNotFound, .placemarkNotFound].contains(e.code) { return Answer.none }
            catch { return nil }
        }
        catch { return nil }
    }
    /// Newest first, and not without end.
    private func keep() {
        guard let file else { return }
        let left = Dictionary(uniqueKeysWithValues: ways.sorted { $0.value.at > $1.value.at }.prefix(300).map { ($0.key, $0.value) })
        try? JSONEncoder().encode(left).write(to: file, options: .atomic)
    }
}

extension Gem {
    /// How far by road from where the person is, as every row says it: "28 min · 21 mi". Empty until it is measured.
    @MainActor var reach: String { Roads.shared.say(self) }
}
