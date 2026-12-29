import Foundation

/// What the recording says about one place on the way: for sliding back along a route or its height line.
struct Spot: Equatable, Sendable {
    var index: Int
    var date: Date
    var metres: Double, moving: Double
    var climb: Double?
    /// Metres above the sea. Nil when only the shape of the way was measured.
    var height: Double?
    /// Seconds per metre around this place. Nil when standing, or too short to say.
    var pace: Double?
    var heart: Double?
}

extension Run {
    func spot(_ i: Int) -> Spot {
        let i = min(max(i, 0), samples.count - 1), s = samples[i]
        // Half a minute of moving either side: one step between two readings says little about a pace.
        let a = samples[..<i].last { s.t - $0.t >= 30 } ?? samples[0], b = samples[i...].first { $0.t - s.t >= 30 } ?? samples[samples.count - 1]
        let pace = b.t - a.t >= 20 && b.d - a.d >= 10 ? (b.t - a.t) / (b.d - a.d) : nil
        return Spot(index: i, date: start + (s.at ?? s.t), metres: s.d, moving: s.t, climb: s.climb, height: aboveSea ? s.height : nil, pace: pace, heart: s.heart)
    }

    /// The samples that have a position, thinned to at most `count` for drawing, first and last kept. Without a `count` there
    /// is one about every 25 metres of a long way, so its line stays on the road.
    func way(_ count: Int? = nil) -> [Int] {
        let all = samples.indices.filter { samples[$0].point != nil }, count = count ?? min(1_500, max(300, Int(metres / 25)))
        guard all.count > count, count > 1 else { return all }
        return (0..<count).map { all[$0 * (all.count - 1) / (count - 1)] }
    }

    /// Height against distance, 0 to 1 both ways, with the sample each came from. Empty without heights or a way.
    func profile(_ count: Int = 160) -> [(index: Int, x: Double, y: Double)] {
        let all = samples.indices.filter { samples[$0].height != nil }
        guard metres >= 50, all.count > 2, let low = all.map({ samples[$0].height! }).min(), let high = all.map({ samples[$0].height! }).max() else { return [] }
        let step = max(1, all.count / count)
        // At least 30 m tall, so a flat walk looks flat.
        let span = max(30, high - low)
        return (Array(stride(from: 0, to: all.count - 1, by: step)) + [all.count - 1]).map { k in (all[k], samples[all[k]].d / metres, (samples[all[k]].height! - low) / span) }
    }

    /// Where on the way a photo belongs, by its own date and position. `pinned`: it was taken there; without a position
    /// only the time is known. Nil when it is not from this outing: another time, or another place at that time.
    func photo(taken date: Date, at place: Point?) -> (index: Int, pinned: Bool)? {
        let t = date.timeIntervalSince(start)
        guard t >= 0, t <= elapsed, let then = samples.indices.min(by: { abs(wall($0) - t) < abs(wall($1) - t) }) else { return nil }
        // Two minutes either side: a photo can be stamped a little late, and the way may pass the same place twice.
        let near = samples.indices.filter { samples[$0].point != nil && abs(wall($0) - t) <= 120 }
        guard let place, let best = near.min(by: { samples[$0].point!.distance(to: place) < samples[$1].point!.distance(to: place) }) else { return (then, false) }
        return samples[best].point!.distance(to: place) <= 150 ? (best, true) : nil
    }
    private func wall(_ i: Int) -> Double { samples[i].at ?? samples[i].t }
}
