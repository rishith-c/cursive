import Foundation
import Observation
import SwiftData
import UIKit

/// An outing in progress as it stands on disk, so nothing is lost when the app is closed, killed or crashes.
struct Unfinished: Codable, Sendable {
    var id: UUID
    var plan: Plan
    var kind: OutingKind
    var recorder: Recorder
    var trip: RoundTrip?
    /// When this was written: the recording is known up to here.
    var saved: Date

    /// The outing as if Finish had been pressed when this was written.
    var run: Run {
        var r = recorder
        r.finish(at: saved)
        return Run(id: id, start: r.start, mode: kind.rawValue, name: plan.placeName, target: plan.walkMetres.map { $0 * 2 }, r)
    }
    /// The phone stays readable to the app when locked in a pocket, so a checkpoint must not need it unlocked.
    func write(to url: URL) throws { try Packed.encode(self).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    static func read(_ url: URL) -> Unfinished? { try? Packed.decode(Unfinished.self, from: Data(contentsOf: url)) }
}

/// The one outing being recorded. It lives as long as the app, not as long as a screen, so leaving the tracking screen
/// or a redraw never touches the recording.
@MainActor @Observable final class Tracker {
    private(set) var live: LiveRun?
    /// An outing the app was closed in the middle of. Offer to resume it or save it.
    private(set) var unfinished: Unfinished?
    /// Why the last outing could not be kept, if it could not.
    private(set) var failure: String?
    /// The tracking screen is open, so nothing else has to say that an outing is being recorded.
    var watched = false
    @ObservationIgnored let outings: Outings
    @ObservationIgnored let health = Health()
    @ObservationIgnored private let file: URL
    static var units: Units { Locale.current.measurementSystem == .metric ? .kilometres : .miles }
    static var file: URL { URL.applicationSupportDirectory.appending(path: "outing-in-progress") }

    init(_ context: ModelContext, file: URL = Tracker.file) {
        outings = Outings(context); self.file = file
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        unfinished = Unfinished.read(file)
        // Killed between saving and tidying up: it is already kept.
        if let u = unfinished, outings.one(u.id) != nil { forget() }
        for name in [UIApplication.didEnterBackgroundNotification, UIApplication.willTerminateNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in MainActor.assumeIsolated { self?.live?.tick(); self?.checkpoint() } }
        }
    }

    /// Starts recording an outing. One at a time: while one runs, this does nothing.
    func start(_ plan: Plan, kind: OutingKind = .hike) {
        guard live == nil else { return }
        saveUnfinished()   // a new outing takes its place on disk
        guard unfinished == nil else { return }
        let route = plan.walk.count > 1
            ? Route(name: plan.placeName, metres: plan.walkMetres ?? 0, points: plan.walk.map { Point(lat: $0[0], lon: $0[1]) }, turns: []) : nil
        record(LiveRun(plan: plan, kind: kind, name: plan.placeName, target: (plan.walkMetres ?? 0) * 2, route: route, units: Self.units))
    }

    private func record(_ run: LiveRun) {
        live = run
        run.checkpoint = { [weak self] in self?.checkpoint() }
        checkpoint()
        run.begin(health: health)
    }

    private func checkpoint() { try? live?.unfinished?.write(to: file) }
    private func forget() { unfinished = nil; try? FileManager.default.removeItem(at: file) }

    /// Stops and keeps the outing on the phone, before any screen shows it.
    @discardableResult func finish() -> Run? {
        guard let live else { return nil }
        let run = live.finish()
        checkpoint()
        self.live = nil
        if let plan = live.plan { keep(run, plan) }
        return run
    }

    /// Goes on with the outing the app was closed in the middle of.
    func resumeUnfinished() {
        guard live == nil, let u = unfinished else { return }
        unfinished = nil
        record(LiveRun(u, units: Self.units))
    }
    /// Keeps it as it was when the app was closed.
    func saveUnfinished() { if let u = unfinished { keep(u.run, u.plan) } }

    /// The copy on disk goes only once the outing is safely in the store.
    private func keep(_ run: Run, _ plan: Plan) {
        do { try outings.save(run, plan: plan); failure = nil; forget() }
        catch { failure = "This outing could not be saved yet. Cursive will offer it again when you next open the app." }
    }
}
