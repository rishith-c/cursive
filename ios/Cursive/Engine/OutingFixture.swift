#if DEBUG
import CoreLocation
import SwiftData
import SwiftUI

/// Made-up outings for pictures and UI tests: `-outing live`, `paused`, `run`, `ride`, `noroute`, `runpaused`, `lost`, `arrived`, `sea`, `start`, and finished ones:
/// `finished`, `dawn` (two and a half hours: `-clock 9:10` starts it before a winter sunrise), `day` (twelve hours), `rode`, `nogps`, `noland`, `history`, `empty`, `you`, `younone`, `yougps`, `compare`, `different`, `splits`, `patch`, `story`, `medal`, `medalshare`, `stamp` (with a photo, and the book after it), `stampland` (without one), `stampgone` (its photo is no longer on the phone), `book` (with `-places N` and `-look Colour`). The ways are drawn by a
/// formula, nobody walked them, and they live in a store of their own that is thrown away.
@MainActor enum OutingFixture {
    /// With `-real` a live one is kept in the app's own store and file, so the app launched again by iOS, without these
    /// arguments, finds it: for the tests of a killed app.
    static var real: Bool { ProcessInfo.processInfo.arguments.contains("-real") }
    static var name: String? { let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: "-outing").flatMap { a.indices.contains($0 + 1) ? a[$0 + 1] : nil } }
    /// `sea` is out on the open sea, where there is no land to draw.
    static var top: Point { name == "sea" ? Point(lat: 36.2, lon: -125.4) : Point(lat: 37.9235, lon: -122.5965) }

    static func way(_ k: Double, side: Double = 1, to top: Point = top, size: Double = 1) -> Point {
        let r = (1 - k) * size
        return top.moved(east: -1500 * r + 170 * sin(k * 9) * r, north: side * (-1150 * r + 210 * sin(k * 6 + 1) * r))
    }
    /// The day's real sunrise there, or after it the real sunset. Start with `-clock 7:08` for a hike before a winter dawn.
    static func plan(route: Bool = true) -> Plan {
        let sun = Sun.crossings(-0.833, on: Clock.now, lat: top.lat, lon: top.lon), rise = sun.rise ?? Clock.now, dawn = rise > Clock.now
        var p = Plan(placeID: "fixture-east-peak", placeName: "East Peak", kind: .peak, lat: top.lat, lon: top.lon, moment: dawn ? rise : sun.set ?? Clock.now, momentName: dawn ? "Sunrise" : "Sunset")
        guard route else { return p }
        let line = (0...120).map { way(Double($0) / 120) }
        p.walk = line.map { [$0.lat, $0.lon] }; p.walkMetres = zip(line, line.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }
        return p
    }
    /// A recorder that has walked to `k` of the way, ending now.
    static func recorder(to k: Double, seconds: Double, kind: OutingKind, end: Date = Clock.now, side: Double = 1, wave: Double = 0.12, place: Point = top, size: Double = 1) -> (Recorder, RoundTrip?) {
        var r = Recorder(start: end - seconds, kind: kind), trip = plan().walk.isEmpty ? nil : RoundTrip(to: Route(name: "", metres: 0, points: plan().walk.map { Point(lat: $0[0], lon: $0[1]) }, turns: []))
        let n = Int(seconds / 5)
        for i in 0...n {
            let u = Double(i) / Double(n), at = k * (u + wave * sin(u * .pi * 2) / .pi / 2), p = way(at, side: side, to: place, size: size)
            r.rise(to: 500 + 284 * at + 14 * sin(at * 11), by: .gps)
            r.add(Fix(time: r.start + u * seconds, point: p, accuracy: 5)); trip?.update(p)
        }
        r.tick(at: end, force: true)
        return (r, trip)
    }

    /// Finished outings, newest last, kept in the throw-away store.
    static func seed(_ t: Tracker) {
        let day = 86_400.0, now = Clock.now
        func keep(_ p: Plan, _ kind: OutingKind, ago: Double, seconds: Double, side: Double = 1, wave: Double = 0.12, to k: Double = 1, gps: Bool = true, size: Double = 1) {
            var r = recorder(to: k, seconds: seconds, kind: kind, end: now - ago * day, side: side, wave: wave, place: Point(lat: p.lat, lon: p.lon), size: size).0
            if !gps { r = Recorder(start: now - ago * day - seconds, kind: kind); r.tick(at: now - ago * day, force: true) }
            r.finish(at: now - ago * day)
            _ = try? t.outings.save(Run(id: UUID(), start: r.start, mode: kind.rawValue, name: p.placeName, target: nil, r), plan: p)
        }
        var beach = plan(route: false); beach.placeID = "fixture-rodeo"; beach.placeName = "Rodeo Beach"; beach.kind = .beach; beach.lat = 37.8324; beach.lon = -122.5383
        // Open sea: no land there to draw.
        var sea = beach; sea.placeID = "fixture-sea"; sea.placeName = "Far Bank"; sea.lat = 36.2; sea.lon = -125.4
        switch name {
        case "stampgone": var p = plan(); p.shot = Shot(file: "gone.jpg", source: .commons, credit: "Photo: gone", colours: [], quality: 1); keep(p, .hike, ago: 0, seconds: 1711)
        case "stamp", "story":
            // `-stampphotos` gives East Peak its own photo.
            var p = plan(); p.shot = Dump.stampPhotos.first { $0.name == "East Peak" }?.shot ?? SkyPhotos.aboveCloud; keep(p, .hike, ago: 0, seconds: 1711)
        case "finished", "patch", "stampland", "medal", "medalshare": keep(plan(), .hike, ago: 0, seconds: 1711)
        case "dawn": keep(plan(), .hike, ago: 0, seconds: 9000, size: 1.6)
        case "day": keep(plan(), .hike, ago: 0, seconds: 43_200, size: 3)
        case "rode": keep(plan(), .ride, ago: 0, seconds: 1980, size: 3.4)
        case "nogps", "yougps": keep(plan(), .hike, ago: 0, seconds: 1938, gps: false)
        case "noland": keep(sea, .ride, ago: 0, seconds: 420)
        case "history", "you", "compare", "splits":
            keep(plan(), .hike, ago: 30, seconds: 1755, wave: 0.02)
            keep(plan(), .hike, ago: 17, seconds: 1816, wave: 0.3)
            keep(beach, .run, ago: 1, seconds: 742, side: -1)
            keep(plan(), .hike, ago: 0, seconds: 1711)
        case "different":
            keep(plan(), .hike, ago: 40, seconds: 1500, gps: false)
            keep(plan(), .hike, ago: 17, seconds: 1816, side: -1)
            keep(plan(), .hike, ago: 0, seconds: 1711)
        default: break
        }
    }
    static func apply(_ t: Tracker) {
        let kind: OutingKind = name == "run" || name == "runpaused" ? .run : name == "ride" ? .ride : .hike
        switch name {
        case "live", "paused", "run", "ride", "noroute", "runpaused", "lost", "arrived", "sea":
            let at = name == "arrived" ? 1 : 0.9, stopped = name?.hasSuffix("paused") == true
            var (r, trip) = recorder(to: at, seconds: kind == .hike ? 1540 : kind == .run ? 530 : 260, kind: kind)
            if stopped { r.pause(at: Clock.now) }
            let u = Unfinished(id: UUID(), plan: plan(route: name != "noroute"), kind: kind, recorder: r, trip: name == "noroute" ? nil : trip, saved: Clock.now)
            t.resume(u)
            t.live?.take([CLLocation(coordinate: way(at, to: top).coordinate, altitude: 0, horizontalAccuracy: 5, verticalAccuracy: -1, timestamp: Clock.now)])
            if stopped { t.live?.toggle() }
            // A GPS that goes on hearing the person where they are, except in `lost`.
            else if name != "lost" { Task { while let live = t.live { live.take([CLLocation(coordinate: way(at, to: top).coordinate, altitude: 0, horizontalAccuracy: 5, verticalAccuracy: -1, timestamp: Clock.now)]); try? await Task.sleep(for: .seconds(4)) } } }
        default: seed(t)
        }
    }
    private static func tomorrow(_ hour: Double) -> Date { Calendar.current.startOfDay(for: Clock.now + 86_400) + hour * 3_600 }
    @ViewBuilder static var screen: some View {
        NavigationStack {
            switch name {
            case "finished", "dawn", "day", "rode", "nogps", "noland": Finished()
            case "compare", "different": Finished(page: .compare)
            case "splits": Finished(page: .splits)
            case "medal": Finished(page: .medal)
            case "medalshare": Finished(page: .medalshare)
            case "patch", "stampland", "stampgone": Finished(page: .patch)
            case "stamp": StampThenBook()
            case "story": Finished(page: .story)
            // `light`: a place without an outing, through tomorrow; `lightcloud`: with a made-up forecast.
            case "light", "lightcloud": ScrollView { DayLand(place: top, opens: tomorrow(7.4), hours: name == "light" ? [] : (5...19).map { SkyHour(date: tomorrow(Double($0)), low: 0.9 - 0.06 * Double($0 - 5), mid: 0, high: 0, rain: 0, wind: 2, daylight: true) }) }.background(Kit.paper).ignoresSafeArea(edges: .top)
            // With `-places N`.
            case "book": BookPage(finder: Finder(), look: Dump.args.firstIndex(of: "-look").flatMap { BookPage.Look(rawValue: Dump.args[$0 + 1]) } ?? .grid)
            case "history", "empty": HistoryView()
            case "you", "younone", "yougps":
                ScrollView { WeekCard().padding(Kit.margin) }.background(Kit.paper).floatingBar(fade: Spacing.x32) { TabBar(tab: .constant(.you)) }.toolbarVisibility(.hidden, for: .navigationBar)
            default: TrackingView(plan: plan())
            }
        }
    }
    /// The picture that is shared, as it is made, not the view it is made from.
    private struct StoryPicture: View {
        var plan: Plan, run: Run
        @State private var made: UIImage?
        var body: some View {
            ZStack { Kit.paper; if let made { Image(uiImage: made).resizable().scaledToFit().accessibilityIdentifier("story") } }.task {
                let land = await LandStill.image(of: Point(lat: plan.lat, lon: plan.lon), on: run.start, side: 640)
                made = await StoryCard(plan: plan, run: run, units: Tracker.units, name: plan.placeName, land: land).image()
                try? made?.pngData()?.write(to: URL.documentsDirectory.appending(path: "story.png"))
            }
        }
    }
    private struct StampThenBook: View {
        @State private var book = false
        var body: some View { Group { if book { BookPage(finder: Finder()) } else { Finished(page: .patch) } }.environment(\.goHome) { _ in book = true } }
    }
    private struct Finished: View {
        @Query(Outings.newestFirst) private var all: [Outing]
        enum Page { case summary, compare, splits, patch, story, medal, medalshare }
        var page = Page.summary
        var body: some View {
            if let o = all.first, let run = o.run, let plan = o.plan {
                switch page {
                case .summary: SummaryView(run: run, plan: plan)
                case .medal: MedalPage(run: run, plan: plan, why: MedalReason(record: "Your longest hike"))
                case .medalshare: MedalShare(run: run, plan: plan, why: MedalReason(record: "Your longest hike"))
                case .patch: PatchView(plan: plan, run: run, units: Tracker.units)
                case .story: StoryPicture(plan: plan, run: run)
                case .compare: CompareView(place: o)
                case .splits: SplitsView(run: run, place: Point(lat: plan.lat, lon: plan.lon), name: plan.placeName)
                }
            }
        }
    }
}
#endif
