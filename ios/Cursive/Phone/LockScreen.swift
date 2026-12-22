import ActivityKit
import ImageIO
import simd
import UIKit
import UniformTypeIdentifiers

/// Keeps the card on the Lock Screen and in the Dynamic Island the same as the recording. Everything on it is the
/// recording's own, as in the app.
@MainActor final class LockScreen {
    typealias State = OutingActivity.ContentState
    private var activity: String?
    private var shown: State?
    /// The picture of the land in this outing, and how to find a place on it.
    private var picture: (data: Data, land: Land, camera: LandCamera)?
    private var drawing = false
    /// How often the distance is brought up to date. The clock on the card runs by itself.
    static let every = 15.0
    nonisolated static let size = CGSize(width: 226, height: 142)

    /// A card from before the app was closed belongs to the unfinished outing on disk, if there is one: it is kept, so its
    /// buttons can go on with that outing or save it. Otherwise nobody records what it shows, and it goes.
    func launch(keeping u: Unfinished?) {
        let ids = Self.ids
        guard let u, let first = ids.first else { Task { await Self.end(ids) }; return }
        Task { await Self.end(Array(ids.dropFirst())) }
        activity = first
        stopped(u)
    }
    /// The cards up now, and not one put up a moment later.
    static func clear() { let ids = ids; Task { await end(ids) } }
    /// The cards still up: one iOS ended, at a reinstall for one, cannot be shown again.
    private nonisolated static var ids: [String] { Activity<OutingActivity>.activities.filter { [.active, .stale].contains($0.activityState) }.map(\.id) }
    private nonisolated static func end(_ ids: [String]) async { for a in Activity<OutingActivity>.activities where ids.contains(a.id) { await a.end(nil, dismissalPolicy: .immediate) } }
    private nonisolated static func update(_ id: String, _ content: ActivityContent<State>) async { await Activity<OutingActivity>.activities.first { $0.id == id }?.update(content) }

    /// Called every second. iOS is told only when something but the time has changed, and at least every 15 seconds, so
    /// that it knows the app still runs.
    func show(_ live: LiveRun, sure: Bool = false) {
        guard live.plan != nil else { return }
        if activity != nil, let shown, shown.mode == mode(live), shown.sure == sure, shown.land == picture?.data, Date.now.timeIntervalSince(shown.read) < Self.every { return }
        let front = UIApplication.shared.applicationState == .active
        if front { draw(live) }
        if let a = activity, !Self.ids.contains(a) { activity = nil }
        // iOS lets an app put a card up only while it is on screen; until then this is tried again.
        guard activity != nil || front && ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let new = state(live, sure: sure), content = ActivityContent(state: new, staleDate: Self.stale(new.mode))
        shown = new
        if let activity { Task { await Self.update(activity, content) } }
        else { activity = try? Activity.request(attributes: OutingActivity(place: String(live.name.prefix(40)), kind: live.kind.rawValue.capitalized), content: content).id }
    }
    /// When the card says the app has stopped, if no news came. Never while paused: that card keeps Resume and Finish for
    /// as long as iOS shows it, and nothing is counted meanwhile.
    static func stale(_ mode: State.Mode, from now: Date = .now) -> Date? { mode == .paused ? nil : now + OutingActivity.silence }

    /// Nothing records the outing: it is on disk only. The card stands paused where it was saved, with the picture it had.
    /// Waits for iOS when the app is about to end.
    func stopped(_ u: Unfinished, sure: Bool = false, wait: Bool = false) {
        guard let activity else { return }
        var new = state(LiveRun(u, units: Tracker.units, reopen: false), sure: sure)
        if picture == nil, let old = Self.content(activity), old.land != nil { new.land = old.land; new.way = old.way; new.planned = old.planned }
        shown = new
        let content = ActivityContent(state: new, staleDate: nil)
        guard wait else { Task { await Self.update(activity, content) }; return }
        let done = DispatchSemaphore(value: 0)
        Task.detached { await Self.update(activity, content); done.signal() }
        _ = done.wait(timeout: .now() + 1)
    }
    private nonisolated static func content(_ id: String) -> State? { Activity<OutingActivity>.activities.first { $0.id == id }?.content.state }

    private func mode(_ live: LiveRun) -> State.Mode { live.resting ? .resting : live.paused ? .paused : live.lost ? .lost : live.ahead == .here ? .arrived : .going }

    func end() {
        if activity != nil { Self.clear() }
        activity = nil; shown = nil; picture = nil
    }

    func state(_ live: LiveRun, sure: Bool) -> State {
        var s = State(mode: mode(live),
                      distance: live.accuracy == nil && live.distance == 0 ? nil : live.units.distance(live.distance), unit: live.units.short,
                      moving: live.lost ? live.lastHeard : live.seconds, read: .now - Clock.now.timeIntervalSince(live.now), sure: sure)   // by the phone's own clock, which runs the card
        let plan = live.plan?.walk.map { Point(lat: $0[0], lon: $0[1]) } ?? [], walked = live.run.way(60).compactMap { live.recorder.samples[$0].point }
        if let picture {
            func on(_ p: Point) -> SIMD2<Float>? { picture.land.point(p).flatMap { picture.camera.project($0, aspect: Float(Self.size.width / Self.size.height)) } }
            s.land = picture.data
            s.way = Self.pack(walked.compactMap(on)); s.planned = Self.pack(Self.few(plan, 40).compactMap(on))
        } else {
            // No heights for this place, or none yet: the way on plain paper, north up.
            let on = Self.flat(plan + walked)
            s.way = Self.pack(walked.map(on)); s.planned = Self.pack(Self.few(plan, 40).map(on))
        }
        return s
    }
    private static func flat(_ all: [Point]) -> (Point) -> SIMD2<Float> {
        guard let a = all.first else { return { _ in .zero } }
        let wide = cos(a.lat * .pi / 180), x = all.map { $0.lon * wide }, y = all.map { -$0.lat }, box = CGRect(x: 0.36, y: 0.24, width: 0.5, height: 0.36)
        let left = x.min()!, top = y.min()!, w = x.max()! - left, h = y.max()! - top
        let k = min(box.width * size.width / max(w, 1e-5), box.height * size.height / max(h, 1e-5))   // never closer than a few metres
        return { SIMD2(Float(box.midX + ($0.lon * wide - left - w / 2) * k / size.width), Float(box.midY + (-$0.lat - top - h / 2) * k / size.height)) }
    }
    static func few<T>(_ all: [T], _ n: Int) -> [T] { all.count <= n ? all : (0..<n).map { all[$0 * (all.count - 1) / (n - 1)] } }
    static func pack(_ p: [SIMD2<Float>]) -> Data { Data(p.flatMap { [UInt8(min(1, max(0, $0.x)) * 255), UInt8(min(1, max(0, $0.y)) * 255)] }) }

    /// Makes the picture once the way is known, and again when the person has walked out of it. Only on screen: iOS does not
    /// let an app draw with the graphics chip in the background.
    private func draw(_ live: LiveRun) {
        guard !drawing, let plan = live.plan else { return }
        let place = Point(lat: plan.lat, lon: plan.lon), planned = plan.walk.map { Point(lat: $0[0], lon: $0[1]) }, run = live.run
        let walked = run.way().compactMap { run.samples[$0].point }, aspect = Float(Self.size.width / Self.size.height)
        guard planned.count > 1 || !walked.isEmpty else { return }
        if let picture, let here = walked.last {
            guard let q = picture.land.point(here).flatMap({ picture.camera.project($0, aspect: aspect) }), !(0.04...0.96 ~= q.x && 0.1...0.9 ~= q.y) else { return }
        } else if picture != nil { return }
        drawing = true
        Task {
            defer { drawing = false }
            let all = planned + walked + [place]
            guard let land = try? await Land.load(around: place.coordinate, span: Land.span(of: all), route: planned.isEmpty ? walked : planned), let top = land.point(place) else {
                try? await Task.sleep(for: .seconds(20)); return   // no signal: tried again
            }
            let points = all.compactMap(land.point), from = points.first ?? top, far = points.max { simd_distance($0, from) < simd_distance($1, from) } ?? top
            // Clear of the words on the left and of the button at the lower right.
            let camera = LandCamera.fit(points, yaw: LandCamera.yaw(from: from, to: far), aspect: aspect, room: .init(x: 0.1...0.86, y: 0.26...0.56), nearest: 110)
            let image = await LandStill.picture(land, camera, LandLight(at: live.now, lat: place.lat, lon: place.lon), edge: points.map { simd_dot($0, camera.away) }.max() ?? 0, size: Self.size, scale: 1.1)
            guard live === self.of, let image, let data = Self.small(image) else { return }
            picture = (data, land, camera)
        }
    }
    /// The recording on the card, so a picture that comes late is not put on the next outing.
    private weak var of: LiveRun?
    /// A card kept from before the app was closed stays, and shows the same outing going on.
    func begin(_ live: LiveRun) { of = live; shown = nil; picture = nil; show(live) }

    /// The best quality that fits beside the rest in iOS's 4 KB.
    static func small(_ image: UIImage, most: Int = 2200) -> Data? {
        guard let cg = image.cgImage else { return nil }
        for type in [UTType.heic, .jpeg] {
            for quality in stride(from: 0.8, through: 0.05, by: -0.05) {
                let out = NSMutableData()
                guard let d = CGImageDestinationCreateWithData(out, type.identifier as CFString, 1, nil) else { break }
                CGImageDestinationAddImage(d, cg, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
                if CGImageDestinationFinalize(d), out.length <= most { return out as Data }
            }
        }
        return nil
    }
}
