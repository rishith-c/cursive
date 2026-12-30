#if DEBUG
import Foundation
import SwiftData

/// `-outing year`: thirteen months of made-up outings for the log, the months, the snapshot and the records. Somebody who goes
/// out three or four times a week, gets a little faster, and was away twice. The ways are circles and lines drawn by a formula:
/// nobody went them. The last days are the same on whatever day it is opened.
@MainActor enum YearFixture {
    private struct Made {
        var kind: OutingKind, metres: Double, seconds: Double, hour: Int
        /// Metres up in all.
        var climb = 20.0
        /// Straight to this place and back. Without one it is a round from the door.
        var place: Plan?
    }

    static func seed(_ context: ModelContext, now: Date = Clock.now, calendar: Calendar = .current) {
        var dice = Dice(state: 29)
        for ago in (0...395).reversed() {
            guard let day = calendar.date(byAdding: .day, value: -ago, to: calendar.startOfDay(for: now)) else { continue }
            for m in made(ago, calendar.component(.weekday, from: day), &dice) {
                // Never later than now, also just after midnight.
                let start = min(calendar.date(bySettingHour: m.hour, minute: Int(dice.next(60)), second: 0, of: day) ?? day, now - m.seconds - 300)
                let run = recording(m, start), name = m.place?.placeName ?? Workout.name(m.kind, at: start, calendar: calendar)
                if let o = try? Outing(Run(start: start, mode: m.kind.rawValue, name: name, samples: run), plan: m.place, reached: m.place != nil) { context.insert(o) }
            }
        }
        // All at once: one by one they would hold up the start for seconds.
        try? context.save()
    }

    private static func peak(_ id: String, _ name: String, _ lat: Double, _ lon: Double) -> Plan {
        Plan(placeID: "fixture-" + id, placeName: name, kind: .peak, lat: lat, lon: lon, moment: Clock.now, momentName: "Sunset")
    }
    private static func made(_ ago: Int, _ weekday: Int, _ dice: inout Dice) -> [Made] {
        let east = peak("east-peak", "East Peak", 37.9235, -122.5965), grizzly = peak("grizzly-peak", "Grizzly Peak", 37.8816, -122.2430)
        switch ago {
        case 0: return [Made(kind: .run, metres: 5_060, seconds: 1_622, hour: 7)]
        case 1: return [Made(kind: .walk, metres: 2_250, seconds: 1_620, hour: 17)]
        case 2: return [Made(kind: .hike, metres: 9_300, seconds: 7_740, hour: 9, climb: 640, place: east)]
        case 5: return [Made(kind: .run, metres: 6_420, seconds: 2_250, hour: 7)]
        case 8: return [Made(kind: .run, metres: 4_830, seconds: 1_680, hour: 7)]
        case 9: return [Made(kind: .ride, metres: 24_300, seconds: 4_380, hour: 10, climb: 180)]
        case 12: return [Made(kind: .run, metres: 5_020, seconds: 1_665, hour: 18)]
        case 3, 4, 6, 7, 10, 11, 13: return []
        // Away.
        case 136...151, 262...271: return []
        default: break
        }
        // From 0 a year ago to 1 today.
        let form = 1 - Double(ago) / 395, pace = 0.405 - 0.065 * form + 0.03 * dice.next(1)
        func run(_ metres: Double, _ hour: Int) -> Made { Made(kind: .run, metres: metres, seconds: metres * pace, hour: hour, climb: 10 + dice.next(30)) }
        switch weekday {
        case 3: return dice.next(1) < 0.82 ? [run(3_600 + 1_700 * form + dice.next(900), 7)] : []
        case 5: return dice.next(1) < 0.7 ? [run(4_200 + 2_000 * form + dice.next(1_200), 18)] : []
        case 7:
            let luck = dice.next(1)
            if luck < 0.34 { return [Made(kind: .hike, metres: 9_300, seconds: 8_900 - 700 * form + dice.next(700), hour: 9, climb: 640, place: east)] }
            if luck < 0.5 { return [Made(kind: .hike, metres: 6_200, seconds: 5_600 + dice.next(900), hour: 10, climb: 330, place: grizzly)] }
            return luck < 0.72 ? [Made(kind: .ride, metres: 16_800 + dice.next(9_000), seconds: 3_500 + dice.next(1_300), hour: 10, climb: 120)] : []
        case 1: return dice.next(1) < 0.55 ? [Made(kind: .walk, metres: 2_400 + dice.next(2_200), seconds: 1_800 + dice.next(1_500), hour: 16)] : []
        case 2: return dice.next(1) < 0.3 ? [Made(kind: .walk, metres: 1_900 + dice.next(900), seconds: 1_500 + dice.next(600), hour: 12)] : []
        default: return []
        }
    }

    /// A reading every twelve seconds, a little faster in the middle than at both ends.
    private static func recording(_ m: Made, _ start: Date) -> [Sample] {
        let count = max(20, Int(m.seconds / 12)), door = Point(lat: 37.8030, lon: -122.4600), top = m.place.map { Point(lat: $0.lat, lon: $0.lon) }
        return (0...count).map { i in
            let u = Double(i) / Double(count), k = u - 0.03 * sin(u * 2 * .pi), d = m.metres * k
            // The way up is steeper than the way back takes time.
            let up = m.place == nil ? k : min(1, k * 2), height = m.place == nil ? m.climb * sin(k * .pi) : m.climb * (k < 0.5 ? k * 2 : 2 - k * 2)
            let point = top.map { $0.moved(east: 0, north: -abs(m.metres / 2 - d)) } ?? round(d, m.metres, door)
            return Sample(t: u * m.seconds, d: d, climb: m.climb * up, height: height, point: point, at: u * m.seconds)
        }
    }
    private static func round(_ d: Double, _ all: Double, _ door: Point) -> Point {
        let r = all / 2 / .pi, a = d / r
        return door.moved(east: r * (1 - cos(a)), north: r * sin(a))
    }

    /// The same numbers every time.
    private struct Dice {
        var state: UInt64
        mutating func next(_ most: Double) -> Double {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53) * most
        }
    }
}
#endif
