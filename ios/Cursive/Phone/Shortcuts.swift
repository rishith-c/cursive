import AppIntents
import SwiftUI

/// "Start a run with Cursive": from Siri, Shortcuts, Spotlight and the Action button. The app opens, counts down and records.
/// In a shortcut, and so on the Action button, it can be a run of three miles or a walk of half an hour.
struct StartWorkout: StartWorkoutIntent {
    static let title: LocalizedStringResource = "Start a workout"
    static let description = IntentDescription("Records a run, walk, hike or ride.")
    static let supportedModes: IntentModes = .foreground(.immediate)
    /// iOS wants it under this name, to offer the four by itself.
    @Parameter(title: "Workout", default: .run) var workoutStyle: Sport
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
    static var suggestedWorkouts: [StartWorkout] { Sport.allCases.map { StartWorkout(style: $0) } }
    var displayRepresentation: DisplayRepresentation { Sport.caseDisplayRepresentations[workoutStyle] ?? "Workout" }

    @MainActor func perform() async throws -> some IntentResult {
        try await members()
        Asked.shared.workout = Workout(kind: OutingKind(rawValue: workoutStyle.rawValue) ?? .run, aim: Self.aim(distance, time))
        return .result()
    }
    /// The distance before the time. What no outing can be is left open.
    static func aim(_ distance: Measurement<UnitLength>?, _ time: Measurement<UnitDuration>?) -> Workout.Aim {
        if let m = distance?.converted(to: .meters).value, (100...1_000_000).contains(m) { return .distance(m) }
        if let s = time?.converted(to: .seconds).value, (60...86_400).contains(s) { return .time(s) }
        return .open
    }
}

/// "Start a Cursive workout", with no sport said: the one of last time.
struct StartAgain: AppIntent {
    static let title: LocalizedStringResource = "Start the last sport again"
    static let supportedModes: IntentModes = .foreground(.immediate)
    @MainActor func perform() async throws -> some IntentResult {
        try await members()
        Asked.shared.workout = .again()
        return .result()
    }
}

/// "Take me on a 3 mile run with Cursive."
struct StartRun: AppIntent {
    static let title: LocalizedStringResource = "Start a run"
    static let supportedModes: IntentModes = .foreground(.immediate)
    @Parameter(title: "Distance") var length: RunLength
    @MainActor func perform() async throws -> some IntentResult {
        try await members()
        Asked.shared.workout = length.workout
        return .result()
    }
}

/// The lengths Siri is taught by name, before the app was ever opened: so all ten are fixed, and each is a whole run.
enum RunLength: String, AppEnum {
    case mile1, miles2, miles3, miles5, miles10, km1, km2, km3, km5, km10
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Distance"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .mile1: .init(title: "1 mile run"), .miles2: .init(title: "2 mile run"), .miles3: .init(title: "3 mile run"), .miles5: .init(title: "5 mile run"), .miles10: .init(title: "10 mile run"),
        .km1: .init(title: "1 km run"), .km2: .init(title: "2 km run"), .km3: .init(title: "3 km run"), .km5: .init(title: "5 km run", synonyms: ["5K run"]), .km10: .init(title: "10 km run", synonyms: ["10K run"]),
    ]
}

/// What Siri knows without anybody setting it up. iOS takes ten of these at most, and a sentence one value at most. Each
/// sentence stands in every language in AppShortcuts.strings; `SiriTests` compares the two.
struct CursiveShortcuts: AppShortcutsProvider {
    static let shortcutTileColor: ShortcutTileColor = .blue
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartAgain(), phrases: [
            "Start a \(.applicationName) workout", "Begin a \(.applicationName) workout", "Start a workout with \(.applicationName)", "Record a workout with \(.applicationName)",
        ], shortTitle: "Start a workout", systemImageName: "figure.run")
        AppShortcut(intent: StartWorkout(), phrases: [
            "Start a \(\.$workoutStyle) with \(.applicationName)", "Start a \(\.$workoutStyle) in \(.applicationName)", "Record a \(\.$workoutStyle) with \(.applicationName)", "Track my \(\.$workoutStyle) with \(.applicationName)",
        ], shortTitle: "Workout", systemImageName: "figure.outdoor.cycle")
        AppShortcut(intent: StartRun(), phrases: [
            "Take me on a \(\.$length) with \(.applicationName)", "Start a \(\.$length) with \(.applicationName)",
        ], shortTitle: "Start a run", systemImageName: "point.bottomleft.forward.to.point.topright.scurvepath")
        AppShortcut(intent: PauseWorkout(), phrases: [
            "Pause my \(.applicationName) workout", "Pause my workout in \(.applicationName)",
        ], shortTitle: "Pause", systemImageName: "pause.fill")
        AppShortcut(intent: ResumeWorkout(), phrases: [
            "Resume my \(.applicationName) workout", "Continue my workout in \(.applicationName)",
        ], shortTitle: "Resume", systemImageName: "play.fill")
        AppShortcut(intent: FinishWorkout(), phrases: [
            "Finish my \(.applicationName) workout", "End my workout in \(.applicationName)",
        ], shortTitle: "Finish", systemImageName: "flag.checkered")
        AppShortcut(intent: MyWeek(), phrases: [
            "How is my week in \(.applicationName)", "How was my week in \(.applicationName)",
        ], shortTitle: "This week", systemImageName: "calendar")
        AppShortcut(intent: MyStreak(), phrases: [
            "What is my streak in \(.applicationName)", "How long is my \(.applicationName) streak",
        ], shortTitle: "Day streak", systemImageName: "checkmark.circle")
        AppShortcut(intent: BestMorning(), phrases: [
            "When is the best morning in \(.applicationName)", "Find the best morning with \(.applicationName)",
        ], shortTitle: "Best mornings", systemImageName: "sunrise")
    }
}

/// What was asked for from outside the app and is not begun yet.
@MainActor @Observable final class Asked {
    static let shared = Asked()
    var workout: Workout?
}
