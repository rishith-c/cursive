import CoreLocation
import Observation

/// Where the phone is, followed while a screen that starts a workout is open: the map stands around the person, and the
/// GPS already has its first good reading when they press Start. It asks for nothing by itself: Start asks. When location
/// is allowed while the screen is open, it begins to follow then.
@MainActor @Observable final class Around {
    /// Where the person is. Nil until the phone says so: a town typed in, or the place the photos are from, is not here.
    private(set) var here: Point?
    /// Metres, as the GPS gives it. Nil before the first reading.
    private(set) var accuracy: Double?
    /// What the phone may tell.
    private(set) var permission = Permission.notAsked
    @ObservationIgnored private lazy var asking = PhonePermissions()
    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored private var open = false
    /// Further off than this it is another street.
    private static let good = 100.0

    /// Where a way can begin: a reading of now, and not the place the phone knew last.
    var start: Point? { accuracy.map { $0 <= Self.good } == true ? here : nil }

    func follow() {
        open = true
        asking.changed = { [weak self] in self?.look() }
        look()
    }
    func stop() { open = false; following?.cancel(); following = nil }
    /// Only for a tap on what cannot be done without it: iOS shows its question. Where only an approximate place is
    /// allowed, it asks for the exact one, this time.
    func ask() { if permission == .approximate { Task { await asking.askPrecise(); look() } } else { asking.askLocation() } }

    private func look() {
        if permission != asking.location { permission = asking.location }
        #if DEBUG
        // A made-up outing has its place from its own story.
        if OutingFixture.name != nil { if here == nil { here = Here.known.map { Point($0.coordinate) }; accuracy = 5 }; return }
        #endif
        // An approximate place is several kilometres off: no map of it, and nothing to wait for.
        guard open, permission == .allowed else { following?.cancel(); following = nil; return }
        guard following == nil else { return }
        // Where the phone was minutes ago, by its own clock, is where it is until it says more: the map need not begin empty.
        if here == nil, let l = Here.manager.location, l.timestamp.timeIntervalSinceNow > -600, (0...Self.good).contains(l.horizontalAccuracy) { here = Point(l.coordinate) }
        following = Task { [weak self] in
            do {
                for try await u in CLLocationUpdate.liveUpdates(.fitness) {
                    guard let self, !Task.isCancelled else { return }
                    if let l = u.location { hear(l) }
                }
            } catch {}
            if !Task.isCancelled { self?.following = nil }
        }
    }
    private func hear(_ l: CLLocation) {
        guard l.horizontalAccuracy >= 0 else { return }
        accuracy = l.horizontalAccuracy
        guard l.horizontalAccuracy <= Self.good else { return }
        // Someone standing still stands still on the map.
        let p = Point(l.coordinate)
        if here.map({ $0.distance(to: p) >= 3 }) ?? true { here = p }
    }
}
