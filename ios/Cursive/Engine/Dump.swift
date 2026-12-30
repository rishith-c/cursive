#if DEBUG
import CoreLocation
import MapKit
import Foundation
import SwiftData

/// Debug only: `-dump "sentence"` runs the whole ask on the simulator's location and prints what was found, then quits.
@MainActor enum Dump {
    static let args = ProcessInfo.processInfo.arguments
    /// Opened by a person, not by a test with its switches.
    static let byHand = !args.dropFirst().contains { $0.hasPrefix("-") && !$0.hasPrefix("-NS") } && ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
        // iOS opens the app itself from a message or the Lock Screen: in a test that began with -doorless (`Gate`), let in.
        && !UserDefaults.standard.bool(forKey: "doorless")

    /// -osmfixture: three real Bay Area summits with their mapped heights and one beach (for the sea-horizon sunset), as
    /// Overpass returns them, instead of the network.
    static func useFixtures() {
        guard args.contains("-osmfixture") else { return }
        func row(_ id: String, _ kind: String, _ name: String, _ lat: Double, _ lon: Double, _ ele: Double?, _ photo: String?, _ author: String?, _ licence: String?, quality: Double = 0.8) -> String {
            let here = CLLocation(latitude: 37.7749, longitude: -122.4194).distance(from: CLLocation(latitude: lat, longitude: lon)) / 1_000
            func q(_ s: String?) -> String { s.map { "\"\($0)\"" } ?? "null" }
            return #"{"id":"\#(id)","kind":"\#(kind)","name":"\#(name)","lat":\#(lat),"lon":\#(lon),"ele_m":\#(ele.map { "\($0)" } ?? "null"),"region":"US-CA","quality":\#(quality),"known":false,"photo_file":\#(q(photo)),"photo_author":\#(q(author)),"photo_license":\#(q(licence)),"distance_km":\#(here)}"#
        }
        // -peaks: three more, so the results show a full list.
        var rows = [row("osm:node/358772160", "peak", "East Peak", 37.9293, -122.5776, 784, "Gardner Lookout plaque, wide view (cropped).jpg", "Frank Schulenburg", "CC BY-SA 4.0"),
                    row("osm:node/358772161", "peak", "Mount Davidson", 37.7383, -122.4536, 282, "View from Mount Davidson (4426561600).jpg", "Daniel Ramirez", "CC BY 2.0"),
                    row("osm:node/358772162", "peak", "Mount Diablo", 37.8813, -121.9142, 1173, nil, nil, nil),
                    row("osm:node/358772170", "beach", "Rodeo Beach", 37.8320, -122.5390, nil, "Rodeo Beach, Marin Headlands (October 2026).jpg", "Ben1152000", "CC BY-SA 4.0")]
        if args.contains("-peaks") {
            rows += [row("osm:node/358772163", "peak", "Mount Livermore", 37.8606, -122.4307, 240, nil, nil, nil),
                     row("osm:node/358772164", "peak", "San Bruno Mountain", 37.6930, -122.4390, 400, "San Bruno Mountain Park (4442600140).jpg", "Daniel Ramirez", "CC BY 2.0"),
                     row("osm:node/358772165", "peak", "Twin Peaks", 37.7544, -122.4477, 281, "View from Twin Peaks, San Francisco 2023-02-19 09.jpg", "The wub", "CC BY-SA 4.0")]
        }
        // -more: three places without a photo and below the card bar, for Discover's plain rows under the cards.
        if args.contains("-more") {
            rows += [row("osm:node/358772180", "view", "Lands End Lookout", 37.7799, -122.5110, nil, nil, nil, nil, quality: 0.4),
                     row("osm:node/358772181", "waterfall", "Fern Creek Falls", 37.9010, -122.5900, nil, nil, nil, nil, quality: 0.4),
                     row("osm:node/358772182", "peak", "Mount Sutro", 37.7580, -122.4570, 277, nil, nil, nil, quality: 0.3)]
        }
        PlacesAPI.fixture = Data(("[" + rows.joined(separator: ",") + "]").utf8)
    }

    /// -stampphotos FOLDER: real photos from a folder of the Mac, "01 East Peak.jpg", for the pictures of the book. The
    /// tests do without them.
    static let stampPhotos: [(name: String, shot: Shot)] = {
        guard let i = args.firstIndex(of: "-stampphotos"), i + 1 < args.count, let files = try? FileManager.default.contentsOfDirectory(atPath: args[i + 1]) else { return [] }
        try? FileManager.default.createDirectory(at: Photos.folder, withIntermediateDirectories: true)
        return files.filter { $0.hasSuffix(".jpg") }.sorted().map { f in
            let name = String(f.dropLast(4).drop { $0.isNumber || $0 == " " }), kept = "stamp " + f
            try? FileManager.default.copyItem(at: URL(fileURLWithPath: args[i + 1]).appending(path: f), to: Photos.folder.appending(path: kept))
            return (name, Shot(file: kept, source: .commons, credit: "Photo: test, Wikimedia Commons", colours: [], quality: 1))
        }
    }()

    /// -places N: N places saved and visited, in memory only, for the You pages.
    static var places: Int? { args.firstIndex(of: "-places").flatMap { $0 + 1 < args.count ? Int(args[$0 + 1]) : nil } }
    static func seed(_ made: Result<ModelContainer, any Error>) {
        guard let n = places, let context = try? made.get().mainContext else { return }
        let names: [(String, Kind)] = [("East Peak", .peak), ("Mount Davidson", .peak), ("Lands End Lookout", .view), ("Rodeo Beach", .beach), ("Corona Heights Summit", .peak), ("Immigrant Point Overlook", .view)]
        let own = stampPhotos
        for i in 0..<n {
            let (name, kind) = own.isEmpty ? names[i % names.count] : (own[i % own.count].name, .view)
            let shot = own.isEmpty ? (i % 3 == 2 ? nil : SkyPhotos.all[i % 4]) : own[i % own.count].shot
            let p = Place(Gem(candidate: Candidate(id: "seed\(i)", name: name, kind: kind, metres: 0, latitude: 37.8, longitude: -122.5), shot: shot))
            p.saved = true; p.savedAt = Clock.now - Double(i) * 86_400
            // A stamp every 24 days: 15 are of two years, 60 of five.
            p.visit(Clock.now - Double(i) * 86_400 * 24); if i % 4 == 1 { p.visit(Clock.now - Double(i) * 86_400 * 30) }
            context.insert(p)
        }
    }

    /// -weekend N: the weekend's message opens with N made-up places (4: a Friday before three), to look at its page.
    static var weekend: SkyAlert? {
        guard let i = args.firstIndex(of: "-weekend"), i + 1 < args.count, let n = Int(args[i + 1]) else { return nil }
        let cal = Calendar.current, saturday = cal.nextDate(after: .now, matching: DateComponents(hour: 7, minute: 24, weekday: 7), matchingPolicy: .nextTime)!
        func pick(_ name: String, _ hours: Int, _ shot: Shot?, _ drive: Int?, _ event: SkyEvent) -> SkyPick {
            SkyPick(event: event, words: event == .aboveClouds ? "Fog below, clear above" : "Some cloud to catch the light, clear horizon", score: 1,
                    plan: Plan(placeID: name, placeName: name, kind: .peak, lat: 37.93, lon: -122.58, shot: shot, moment: cal.date(byAdding: .hour, value: hours, to: saturday)!, momentName: "Sunrise", driveMinutes: drive))
        }
        let three = [pick("East Peak", 0, SkyPhotos.aboveCloud, 68, .aboveClouds), pick("Muir Beach", 9, SkyPhotos.overcast, 42, .sunset), pick("Battery Spencer", 24, nil, nil, .sunrise)]
        return SkyAlert(id: "weekend-look", send: .now, title: "", body: "", picks: n > 3 ? [pick("Mount Diablo", -24, SkyPhotos.message, 55, .aboveClouds)] + three : Array(three.prefix(n)))
    }

    /// Debug builds read the sky from Open-Meteo (prototype only); -skyfixed: a made-up good morning tomorrow instead;
    /// -skyfixture good|overcast|clear|jumpy: four whole days of made-up hours for the Sky screen's states (A14).
    static var sky: SkySource {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now))! + 8 * 3600
        if let kind = args.firstIndex(of: "-skyfixture").flatMap({ $0 + 1 < args.count ? args[$0 + 1] : nil }) {
            // With -alertsoon the same sky is there for the next ten minutes, for the launch by the tapped message,
            // which has no arguments.
            if args.contains("-alertsoon") { UserDefaults.standard.set(["kind": kind, "until": Date.now + 600], forKey: "debug sky") }
            return FixedSky(list: skyFixture(kind), delay: slow)
        }
        if let d = UserDefaults.standard.dictionary(forKey: "debug sky"), let kind = d["kind"] as? String, let until = d["until"] as? Date, until > .now, args.count == 1 { return FixedSky(list: skyFixture(kind)) }
        return args.contains("-skyfixed") ? FixedSky(list: [SkyHour(date: tomorrow, low: 0.9, mid: 0.05, high: 0.1, rain: 0, wind: 4, daylight: true)], delay: slow) : OpenMeteoSky()
    }

    /// Debug builds read a trail's weather from Open-Meteo (prototype only), or -trail good|fair|poor|storm|ice|heat|warning
    /// for ten made-up days of it; -trail none: it cannot be reached.
    static var trail: TrailSource {
        guard let kind = args.firstIndex(of: "-trail").flatMap({ $0 + 1 < args.count ? args[$0 + 1] : nil }) else {
            // A test on the fixed places has fixed weather too.
            return args.contains("-osmfixture") || args.contains("-skyfixture") ? FixedTrail(fixed: trailFixture("good")) : OpenMeteoTrail()
        }
        return kind == "none" ? NoTrail() : FixedTrail(fixed: trailFixture(kind))
    }
    private struct NoTrail: TrailSource { func weather(at place: CLLocationCoordinate2D, now: Date) async throws -> TrailWeather { throw URLError(.notConnectedToInternet) } }

    static func trailFixture(_ kind: String, now: Date = Clock.now) -> TrailWeather {
        let cal = Calendar.current, hour = cal.dateInterval(of: .hour, for: now)!.start
        func at(_ i: Int) -> TrailHour {
            let date = hour + Double(i) * 3_600, h = cal.component(.hour, from: date), day = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: date).day ?? 0
            // Warmest at three, coldest at five; every third day is wet in the afternoon.
            let warm = cos(Double(h - 15) / 24 * 2 * .pi), wet = day % 3 == 2 && h > 11
            var x = TrailHour(date: date, temp: 12 + 6 * warm, feels: 11 + 6 * warm, wind: 3, gust: 5, rain: wet ? 0.7 : 0.05, rainMM: wet ? 2 : 0, snowCM: 0,
                              humidity: 0.6, uv: max(0, Int(6 * cos(Double(h - 13) / 14 * .pi))), visibility: 20_000, cloud: wet ? 0.9 : 0.2)
            switch kind {
            case "fair": x.wind = 9; x.gust = 13
            case "poor": x.rain = 0.8; x.rainMM = 2.5; x.cloud = 1
            case "storm": x.thunder = true; x.rain = 0.9; x.rainMM = 6; x.gust = 18
            case "ice": x.temp -= 19; x.feels -= 22; if i < 0 { x.rainMM = 0.6 }
            case "heat": x.temp += 26; x.feels += 28
            default: break
            }
            return x
        }
        return TrailWeather(past: (-47...0).map(at), hours: (0..<240).map(at),
                            warnings: kind == "warning" ? [TrailWarning(title: "High Wind Warning", source: "National Weather Service", severe: true, link: URL(string: "https://www.weather.gov"))] : [])
    }

    /// -slow 5: the fixed forecast and drive arrive after that many seconds, like a slow network.
    static var slow: Double {
        args.firstIndex(of: "-slow").flatMap { $0 + 1 < args.count ? Double(args[$0 + 1]) : nil } ?? 0
    }

    /// good: the Sky screen's second day has fog below the summit from 7 to 9 am, clear after, thin high cloud at
    /// sunset; the other days are poor. weekend: a week with that fog, and a clear evening, on Saturday and
    /// Sunday only. tomorrow: good, and tomorrow at any hour of today. overcast: thick middle and high cloud all day. clear: no fog, so no window.
    static func skyFixture(_ kind: String) -> [SkyHour] {
        let cal = Calendar.current, today = cal.startOfDay(for: Clock.now)
        let now = cal.dateComponents([.hour], from: Clock.now).hour ?? 0
        let goodDay = kind == "tomorrow" || now < 18 ? 1 : 2
        return (0..<(kind == "weekend" ? 7 : 4)).flatMap { d in (0..<24).map { h -> SkyHour in
            let date = cal.date(byAdding: .hour, value: d * 24 + h, to: today)!
            // As the real forecasts have it: day once the sun is up, so the hour before a sunrise is night.
            let light = Sun.altitude(at: date, lat: 37.93, lon: -122.58) > -0.833
            let (low, mid, high): (Double, Double, Double) = switch kind {
            case "overcast": (0.5, 0.95, 0.9)
            // -tripfixture's day is poor and the one after it good.
            case "trip": d == 3 && (7...8).contains(h) ? (0.9, 0.05, 0.1) : (0.3, 0.6, 0.4)
            case "clear": (0.05, 0.05, 0.1)
            case "jumpy": ([0, 0.9, 0.1, 0.8][h % 4], [0, 0.9, 0.1, 0.8][h % 4], 0)
            case "weekend": !cal.isDateInWeekend(date) ? (0.3, 0.6, 0.4) : (7...8).contains(h) ? (0.9, 0.05, 0.1) : (0.1, 0.1, 0.1)
            default: d != goodDay ? (0.3, 0.6, 0.4) : (7...8).contains(h) ? (0.9, 0.05, 0.1) : h >= 15 ? (0.1, 0.1, 0.3) : (0.15, 0.1, 0.1)
            }
            return SkyHour(date: date, low: low, mid: mid, high: high, rain: 0, wind: 4, daylight: light)
        } }
    }
    /// -dragging: the Sky screen's panel drawn as while a finger is on it.
    static var dragging: Bool { args.contains("-dragging") }

    /// -open "sentence": ask it on launch and open the top pick, to look at a place page.
    /// -screen NAME: walk on to one screen of the money path (results, place, builder, ticket, invite, pro) for repeatable screenshots.
    /// With -tab You, a page from there; connect is Apple Health and Apple Watch, as -health and -watch say they stand.
    /// The jump is made once: after a way home the pages are as they are.
    @MainActor static var jumped = false
    static var screen: String? { args.firstIndex(of: "-screen").flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil } }
    /// The Sky screen's moment, in minutes after midnight (`-minute 1200`), for shots at night, noon and sunset.
    static var minute: Int? { args.firstIndex(of: "-minute").flatMap { $0 + 1 < args.count ? Int(args[$0 + 1]) : nil } }
    /// -taps 8, with -weekend N: its message is tapped eight seconds after the start, not at the start itself.
    static var taps: Double? { args.firstIndex(of: "-taps").flatMap { $0 + 1 < args.count ? Double(args[$0 + 1]) : nil } }
    /// -asks 6,20: Siri asks for a run six seconds after the start, and once more twenty seconds later.
    static var asks: [Double] { args.firstIndex(of: "-asks").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }?.split(separator: ",").compactMap { Double($0) } ?? [] }
    static var open: String? { args.firstIndex(of: "-open").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }

    static func runIfAsked() async {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-dump"), i + 1 < args.count else { return }
        let sentence = args[i + 1]
        let start = Date.now
        useFixtures()
        guard let here = await Here.now() else { print("DUMP no location"); exit(1) }
        let (wish, byModel) = await Wish.read(sentence)
        var out: [String: Any] = ["sentence": sentence, "byModel": byModel,
                                  "here": [here.coordinate.latitude, here.coordinate.longitude],
                                  "wish": (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(wish))) ?? [:],
                                  "followUp": wish.followUp?.text ?? NSNull()]
        var w = wish
        if w.followUp != nil { w.answer("Sunset") }
        let finder = GemFinder()
        let sky = Dump.sky
        do { _ = try await AppleSky().hours(at: here.coordinate) } catch { out["weatherKitError"] = "\(error)" }
        let a = await Asker.answer(w, byModel: byModel, here: here, finder: finder, sky: sky)
        out["placesProblem"] = finder.problem.map { "\($0)" } ?? NSNull()
        out["found"] = finder.foundCount
        out["photoLog"] = finder.photoLog
        func row(_ g: Gem) -> [String: Any] {
            ["name": g.name, "kind": g.kind.rawValue, "distance": g.distance, "height": g.height ?? NSNull(), "osm": g.candidate.osm,
             "famous": g.candidate.famous, "photo": g.shot?.source.rawValue ?? NSNull(), "credit": g.shot?.credit ?? NSNull(),
             "colours": g.shot?.colours ?? [], "line": Line.facts(g)]
        }
        out["placesSource"] = args.contains("-osmfixture") ? "fixture (debug)" : "our database"
        out["skySource"] = args.contains("-skyfixed") ? "fixed (debug)" : "Open-Meteo (debug, prototype only)"
        out["pick"] = a.pick != nil ? row(a.pick!) : NSNull()
        out["sky"] = a.sky.map { ["chance": $0.chance.rawValue, "reason": $0.reason] } ?? NSNull()
        var others: [[String: Any]] = []
        for g in a.others.prefix(8) { others.append(row(g)) }
        out["others"] = others
        out["notes"] = a.notes
        if let pick = a.pick, case .plan(let plan) = await Planner.build(pick, wish: w, sky: a.sky, from: here, weather: sky) {
            let f = Date.FormatStyle(date: .abbreviated, time: .shortened)
            var p: [String: Any] = [:]
            p["moment"] = "\(plan.momentName) \(plan.moment.formatted(f))"
            p["steps"] = plan.steps.map { (s: Plan.Step) -> String in "\(s.time.formatted(f))  \(s.title): \(s.detail)" }
            p["bring"] = plan.bring
            p["weather"] = plan.weather ?? "none"
            p["coffee"] = plan.coffee ?? "none"
            p["parking"] = plan.parking ?? "none"
            p["drivePoints"] = plan.drive.count
            p["walkPoints"] = plan.walk.count
            p["notes"] = plan.notes
            out["plan"] = p
        }
        out["seconds"] = Int(Date.now.timeIntervalSince(start))
        let data = try! JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        print("DUMP " + String(decoding: data, as: UTF8.self))
        exit(0)
    }
}
#endif
