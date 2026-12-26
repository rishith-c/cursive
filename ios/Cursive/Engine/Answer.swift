import CoreLocation
import Foundation

/// One plan-ready answer to what someone asked, not a list.
struct Answer: Sendable {
    var wish: Wish
    var byModel: Bool
    var pick: Gem?
    var sky: SkyCall?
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
        var answer = Answer(wish: wish, byModel: byModel)
        let radius = wish.reach()
        var gems = await finder.find(around: here, radius: radius, kinds: wish.kinds, count: 12, dressed: false)
        if gems.isEmpty, let nearest = finder.nearest {
            // Nothing within reach: the nearest that fits, said plainly.
            answer.notes.append("Nothing within \(Gem.distance(radius)). The nearest is \(nearest.distance) away.")
            gems = [nearest]
        }
        guard !gems.isEmpty else {
            answer.notes.append(finder.problem == .offline ? "You are offline, so places cannot be looked up."
                                : finder.problem != nil ? "Places could not be reached just now." : "Nothing was found within \(Gem.distance(radius)).")
            return answer
        }
        if wish.mood == .aboveClouds {
            let high = gems.filter { $0.candidate.ele != nil }.sorted { $0.candidate.ele! > $1.candidate.ele! }
            gems = high + gems.filter { $0.candidate.ele == nil }
        }
        answer.pick = gems.first; answer.others = Array(gems.dropFirst())
        return answer
    }

    /// Above the clouds: the forecast over the highest peaks shown. The pick's own chance is said on its row; when
    /// another peak has a better one, a line says so. Nothing moves.
    static func sky(_ answer: inout Answer, here: CLLocation, source: SkySource) async {
        guard answer.wish.mood == .aboveClouds, let pick = answer.pick else { return }
        let ground = here.verticalAccuracy > 0 ? here.altitude : 0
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
            guard let h = hours[i] else { weatherFailed = true; break }
            calls.append((peak, Sky.aboveClouds(h, relief: peak.candidate.ele! - ground)))
        }
        let rank: [SkyCall.Chance: Int] = [.good: 2, .fair: 1, .poor: 0]
        guard let mine = calls.first(where: { $0.0.id == pick.id }) else {
            answer.notes.append(weatherFailed ? "The weather could not be checked, so the chance of being above the clouds is not known."
                                              : "No peak with a known height was found.")
            return
        }
        answer.sky = mine.1
        let best = calls.max { rank[$0.1.chance]! < rank[$1.1.chance]! }!
        if best.1.chance == .poor { answer.notes.append("No day this week looks likely for being above the clouds. Here is the highest view instead.") }
        else if rank[best.1.chance]! > rank[mine.1.chance]!, let hour = best.1.hour {
            answer.notes.append("\(best.0.name) has the better chance of clouds below: \(AskResults.moment(hour).lowercased()).")
        }
    }
}

extension Answer {
    /// The rows in their order: the pick, then the others.
    var gems: [Gem] { [pick].compactMap { $0 } + others }
    /// The same places with their photos, land and towns; the order stays as it is.
    mutating func dress(_ dressed: [Gem]) {
        func fresh(_ g: Gem) -> Gem { dressed.first { $0.id == g.id } ?? g }
        pick = pick.map(fresh); others = others.map(fresh)
    }
}
