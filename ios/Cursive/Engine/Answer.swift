import CoreLocation
import Foundation

/// One plan-ready answer to what someone asked, not a list.
struct Answer: Sendable {
    var wish: Wish
    var byModel: Bool
    var pick: Gem?
    var sky: SkyCall?
    /// The forecast's word on each of the peaks it was asked for, by the place's id.
    var skies: [String: SkyCall] = [:]
    var others: [Gem] = []
    /// Said plainly when something could not be found or checked.
    var notes: [String] = []
}

@MainActor enum Asker {
    /// The whole answer at once: the rows, dressed, then the sky (the debug dump).
    static func answer(_ wish: Wish, byModel: Bool, here: CLLocation, finder: GemFinder, sky: SkySource? = nil) async -> Answer {
        var a = await rows(wish, byModel: byModel, here: here, finder: finder)
        a.dress(await finder.dress(a.gems))
        await Asker.sky(&a, here: here, source: sky ?? Sky.live)
        return a
    }

    /// The places, ranked, as soon as the database answers (coordinator, 2026-12-21: the first row within 3 s). For
    /// above the clouds the highest peak leads; the forecast is said after, in place, and never reorders the rows.
    static func rows(_ wish: Wish, byModel: Bool, here: CLLocation, finder: GemFinder) async -> Answer {
        // Around the place it names, else around the person; how far each is, is always from the person.
        var a = await rows(wish, byModel: byModel, around: wish.spot?.location ?? here, finder: finder)
        if wish.spot != nil { a.measure(from: here) }
        return a
    }
    private static func rows(_ wish: Wish, byModel: Bool, around centre: CLLocation, finder: GemFinder) async -> Answer {
        var answer = Answer(wish: wish, byModel: byModel)
        let radius = wish.reach(), far = wish.spot == nil ? Roads.time(radius / 750 * 60) : Gem.distance(radius)
        if wish.said == true, wish.spot == nil, let near = wish.near { answer.notes.append(tr("\(near) was not found, so this is near you.")) }
        var gems = await finder.find(around: centre, radius: radius, kinds: wish.kinds, count: 12, dressed: false)
        if gems.isEmpty, let nearest = finder.nearest, let spot = wish.spot {
            answer.notes.append(tr("Nothing like that right at \(spot.name). This is the nearest."))
            gems = [nearest]
        } else if gems.isEmpty, let nearest = finder.nearest {
            // Nothing within reach: the nearest that fits, said plainly.
            answer.notes.append(tr("Nothing within \(far). The nearest is \(nearest.distance) away."))
            gems = [nearest]
        }
        guard !gems.isEmpty else {
            answer.notes.append(finder.problem == .offline ? tr("You are offline, so places cannot be looked up.")
                                : finder.problem != nil ? tr("Places could not be reached just now.") : tr("Nothing was found within \(far)."))
            return answer
        }
        if wish.mood == .aboveClouds {
            let high = gems.filter { $0.candidate.ele != nil }.sorted { $0.candidate.ele! > $1.candidate.ele! }
            gems = high + gems.filter { $0.candidate.ele == nil }
        }
        answer.pick = gems.first; answer.others = Array(gems.dropFirst())
        return answer
    }

    /// "tomorrow morning", inside a sentence.
    private static func moment(_ date: Date, calendar: Calendar = .current) -> String {
        let h = calendar.component(.hour, from: date), day = date.formatted(.dateTime.weekday(.wide).at(calendar.timeZone))
        if calendar.isDateInToday(date) { return h < 12 ? tr("this morning") : h < 17 ? tr("this afternoon") : tr("this evening") }
        if calendar.isDateInTomorrow(date) { return h < 12 ? tr("tomorrow morning") : h < 17 ? tr("tomorrow afternoon") : tr("tomorrow evening") }
        return h < 12 ? tr("\(day) morning") : h < 17 ? tr("\(day) afternoon") : tr("\(day) evening")
    }

    /// Above the clouds: the forecast over the highest peaks shown. The pick's own chance is said on its row; when
    /// another peak has a better one, a line says so. Nothing moves.
    static func sky(_ answer: inout Answer, here: CLLocation, source: SkySource, now: Date = Clock.now) async {
        guard answer.wish.mood == .aboveClouds, let pick = answer.pick else { return }
        // Fog lies on the low land there, not where the person stands.
        let ground: Double? = if let spot = answer.wish.spot { (try? await Relief.grid(around: spot.location.coordinate, cells: 48)).map { Double($0.low) } }
            else if here.verticalAccuracy > 0 { here.altitude } else { await Relief.low(near: here.coordinate) }
        // A town or a rough position has no height of its own, and from the sea every hill is high: then nothing is said.
        guard let ground else { return }
        var calls: [(Gem, SkyCall)] = [], weatherFailed = false
        let peaks = Array(answer.gems.filter({ $0.candidate.ele != nil }).prefix(5))
        // The forecasts side by side, not one after another.
        let hours = await withTaskGroup(of: (Int, [SkyHour]?).self) { g in
            for (i, peak) in peaks.enumerated() { let at = peak.coordinate; g.addTask { (i, try? await source.hours(at: at)) } }
            var got: [Int: [SkyHour]] = [:]
            for await (i, h) in g { if let h { got[i] = h } }
            return got
        }
        for (i, peak) in peaks.enumerated() {
            guard let h = hours[i] else { weatherFailed = true; continue }
            calls.append((peak, call(peak, h, answer.wish)))
        }
        /// The best time for a peak that someone leaving now can still be there for.
        func call(_ peak: Gem, _ h: [SkyHour], _ wish: Wish) -> SkyCall {
            Sky.aboveClouds(h, relief: peak.candidate.ele! - ground, for: wish, lat: peak.coordinate.latitude, lon: peak.coordinate.longitude,
                            first: now + PlanMath.lead(nil, metres: peak.candidate.metres), now: now, calendar: peak.calendar)
        }
        guard let mine = calls.first(where: { $0.0.id == pick.id }) else {
            answer.notes.append(weatherFailed ? tr("The weather could not be checked, so the chance of being above the clouds is not known.")
                                              : tr("No peak with a known height was found."))
            return
        }
        answer.sky = mine.1; answer.skies = Dictionary(calls.map { ($0.0.id, $0.1) }) { a, _ in a }
        var best = calls.max { $0.1.chance < $1.1.chance }!
        // Nothing on the day that was named: the best of the other days is said, before "no day this week".
        if best.1.chance == .poor, answer.wish.dated {
            var any = answer.wish; any.when = .week; any.weekday = nil
            best = peaks.enumerated().compactMap { i, p in hours[i].map { (p, call(p, $0, any)) } }.max { $0.1.chance < $1.1.chance } ?? best
        }
        if best.1.chance == .poor { answer.notes.append(tr("No day this week looks likely for being above the clouds. Here is the highest view instead.")) }
        else if best.1.chance > mine.1.chance, let hour = best.1.hour {
            answer.notes.append(tr("\(best.0.name) has the better chance of clouds below: \(moment(hour, calendar: best.0.calendar))."))
        }
    }
}

extension Answer {
    /// The rows in their order: the pick, then the others.
    var gems: [Gem] { [pick].compactMap { $0 } + others }
    mutating func measure(from here: CLLocation) {
        func far(_ g: Gem) -> Gem { var g = g; g.candidate.metres = CLLocation(latitude: g.candidate.latitude, longitude: g.candidate.longitude).distance(from: here); return g }
        pick = pick.map(far); others = others.map(far)
    }
    /// The same places with their photos, land and towns; the order stays as it is.
    mutating func dress(_ dressed: [Gem]) {
        func fresh(_ g: Gem) -> Gem { dressed.first { $0.id == g.id } ?? g }
        pick = pick.map(fresh); others = others.map(fresh)
    }
}
