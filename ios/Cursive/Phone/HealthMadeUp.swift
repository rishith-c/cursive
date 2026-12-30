#if DEBUG
import Foundation

/// Stands in for Health in pictures and tests, where Health is empty: `-health none|notasked|refused|connected`, or
/// `-health found 42` for forty-two workouts that could come in.
extension Health {
    struct Pretend { var link: HealthLink; var found = 0 }
    static let pretends: Pretend? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-health"), i + 1 < args.count else { return nil }
        return switch args[i + 1] {
        case "none": Pretend(link: .unavailable)
        case "notasked": Pretend(link: .notAsked)
        case "refused": Pretend(link: .asked(saves: false))
        case "found": Pretend(link: .asked(saves: true), found: i + 2 < args.count ? Int(args[i + 2]) ?? 40 : 40)
        default: Pretend(link: .asked(saves: true))
        }
    }()
}

/// Made-up workouts, one every third day back from today.
struct MadeUp: PastSource {
    var count: Int
    /// Its own settings, empty at every start.
    @MainActor static let store: UserDefaults = {
        let name = "health-made-up"
        UserDefaults.standard.removePersistentDomain(forName: name)
        return UserDefaults(suiteName: name) ?? .standard
    }()

    func found(since anchor: Data?) async throws -> (all: [Past], next: Data) {
        guard anchor == nil else { return ([], Data()) }
        let kinds: [OutingKind] = [.run, .hike, .run, .ride, .walk], from = ["Apple Health", "Garmin", "Apple Health"]
        let all = (0..<count).map { i in
            let kind = kinds[i % kinds.count], start = Clock.now - Double(i * 3 + 2) * 86_400, moving = Double(1_500 + i % 7 * 420)
            var p = Past(id: UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", i)) ?? UUID(), kind: kind, start: start, end: start + moving + 90, moving: moving)
            p.metres = moving * (kind == .ride ? 6.1 : kind == .run ? 2.7 : 1.3); p.heart = kind == .run ? 151 : 118; p.source = from[i % from.count]
            return p
        }
        return (all, Data([1]))
    }
    func run(_ past: Past) async throws -> Run { past.run(named: Workout.name(past.kind, at: past.start, calendar: .current), way: [], pulse: [], halts: []) }
}
#endif
