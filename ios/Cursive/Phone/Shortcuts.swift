import AppIntents
import SwiftUI

/// "Start a run with Cursive": from Siri, Shortcuts, Spotlight and the Action button. The app opens, counts down and records.
/// In a shortcut, and so on the Action button, it can be a run of three miles or a walk of half an hour.
struct StartWorkout: AppIntent {
    static let title: LocalizedStringResource = "Start a workout"
    static let description = IntentDescription("Records a run, walk, hike or ride.")
    static let supportedModes: IntentModes = .foreground(.immediate)
    @Parameter(title: "Workout", default: .run) var sport: Sport
    /// Nobody is asked for these two: without them it is an open workout.
    @Parameter(title: "Distance", supportsNegativeNumbers: false) var distance: Measurement<UnitLength>?
    @Parameter(title: "Time") var time: Measurement<UnitDuration>?

    enum Sport: String, AppEnum {
        case run, walk, hike, ride
        static let typeDisplayRepresentation: TypeDisplayRepresentation = "Workout"
        static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
            .run: .init(title: "Run", image: .init(systemName: "figure.run")), .walk: .init(title: "Walk", image: .init(systemName: "figure.walk")),
            .hike: .init(title: "Hike", image: .init(systemName: "figure.hiking")), .ride: .init(title: "Ride", image: .init(systemName: "figure.outdoor.cycle")),
        ]
    }

    @MainActor func perform() async throws -> some IntentResult {
        Asked.shared.workout = Workout(kind: OutingKind(rawValue: sport.rawValue) ?? .run, aim: Self.aim(distance, time))
        return .result()
    }
    /// The distance before the time. What no outing can be is left open.
    static func aim(_ distance: Measurement<UnitLength>?, _ time: Measurement<UnitDuration>?) -> Workout.Aim {
        if let m = distance?.converted(to: .meters).value, (100...1_000_000).contains(m) { return .distance(m) }
        if let s = time?.converted(to: .seconds).value, (60...86_400).contains(s) { return .time(s) }
        return .open
    }
}

struct CursiveShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartWorkout(), phrases: ["Start a \(\.$sport) with \(.applicationName)", "Start a \(\.$sport) in \(.applicationName)", "Start a workout with \(.applicationName)"],
                    shortTitle: "Start a workout", systemImageName: "figure.run")
    }
}

/// What was asked for from outside the app and is not begun yet.
@MainActor @Observable final class Asked {
    static let shared = Asked()
    var workout: Workout?
}
