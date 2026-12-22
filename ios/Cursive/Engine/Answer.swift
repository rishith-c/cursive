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
    static func answer(_ wish: Wish, byModel: Bool, here: CLLocation, finder: GemFinder, sky: SkySource? = nil) async -> Answer {
        let source = sky ?? Sky.live
        var answer = Answer(wish: wish, byModel: byModel)
        let radius = wish.reach()
        var gems = await finder.find(around: here, radius: radius, kinds: wish.kinds, count: 12)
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
        guard wish.mood == .aboveClouds else {
            answer.pick = gems.first; answer.others = Array(gems.dropFirst())
            return answer
        }
        // Above the clouds: check the sky over the highest peaks.
        let ground = here.verticalAccuracy > 0 ? here.altitude : 0
        var calls: [(Gem, SkyCall)] = [], weatherFailed = false
        for peak in gems.filter({ $0.candidate.ele != nil }).sorted(by: { $0.candidate.ele! > $1.candidate.ele! }).prefix(5) {
            do { calls.append((peak, Sky.aboveClouds(try await source.hours(at: peak.coordinate), relief: peak.candidate.ele! - ground))) }
            catch { weatherFailed = true; break }
        }
        let rank: [SkyCall.Chance: Int] = [.good: 2, .fair: 1, .poor: 0]
        if let best = calls.max(by: { rank[$0.1.chance]! < rank[$1.1.chance]! || (rank[$0.1.chance] == rank[$1.1.chance] && $0.0.candidate.ele! < $1.0.candidate.ele!) }) {
            answer.pick = best.0; answer.sky = best.1
            if best.1.chance == .poor { answer.notes.append("No day this week looks likely for being above the clouds. Here is the best view instead.") }
        } else {
            answer.pick = gems.first
            answer.notes.append(weatherFailed ? "The weather could not be checked, so the chance of being above the clouds is not known."
                                              : "No peak with a known height was found.")
        }
        answer.others = gems.filter { $0.id != answer.pick?.id }
        return answer
    }
}
