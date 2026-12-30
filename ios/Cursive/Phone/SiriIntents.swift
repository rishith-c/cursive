import AppIntents
import SwiftUI

/// The outing and the history, for the intents: iOS makes those itself and gives them nothing. Set when the app opens, on
/// screen or behind it.
@MainActor enum Siri { static weak var tracker: Tracker? }

/// One plain sentence for what cannot be done. Siri says it.
struct SiriRefusal: Error, CustomLocalizedStringResourceConvertible {
    var words: String
    var localizedStringResource: LocalizedStringResource { "\(words)" }
}

extension AppIntent {
    /// Cursive is for members. Without a membership the app opens, on its own way in, and Siri says why.
    @MainActor func members() async throws {
        guard PayGate.needed, !PayGate.paid else { return }
        await open(); throw SiriRefusal(words: Tongue.aloud { tr("This needs a Cursive membership.") })
    }
    /// Whoever locked Cursive does not want its numbers read out: the app opens and asks for the face first, or says where the
    /// iPhone's own lock is. By the name of the key, which outlives the lock inside Cursive.
    @MainActor fileprivate func unlocked() async throws {
        guard UserDefaults.standard.bool(forKey: "faceLock") else { return }
        await open(); throw SiriRefusal(words: Tongue.aloud { tr("Open Cursive.") })
    }
    /// The app on screen, where it is not there yet.
    @MainActor fileprivate func open() async { if systemContext.currentMode.canContinueInForeground { try? await continueInForeground(alwaysConfirm: false) } }
}

extension IntentDialog {
    /// Words made in the app. Never as a key: they may hold a percent sign.
    init(_ words: String) { self.init("\(words)" as LocalizedStringResource) }
    /// Said in full, but short above the card that says the rest.
    init(_ a: SiriAnswer) { self.init(full: "\(a.said)", supporting: "\(a.title)") }
}

// MARK: The workout under way

/// By voice in the middle of a run, so without the app on screen.
struct PauseWorkout: PauseWorkoutIntent {
    static let title: LocalizedStringResource = "Pause"
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        try await members()
        let tracker = try Siri.outing()
        tracker.pauseFromLockScreen(true)
        return .result(dialog: IntentDialog(Tongue.aloud { tr("Paused") }))
    }
}

struct ResumeWorkout: ResumeWorkoutIntent {
    static let title: LocalizedStringResource = "Resume"
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        try await members()
        let tracker = try Siri.outing()
        // After iOS closed the app, the GPS starts only with it on screen.
        if tracker.pauseFromLockScreen(false) { try await continueInForeground(alwaysConfirm: false); tracker.pauseFromLockScreen(false) }
        return .result(dialog: IntentDialog(Tongue.aloud { tr("Resumed") }))
    }
}

/// Saying it is sure enough: no second question in the middle of the road.
struct FinishWorkout: AppIntent {
    static let title: LocalizedStringResource = "Finish"
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        try await members()
        let tracker = try Siri.outing()
        guard let run = tracker.finishFromSiri() else { throw SiriRefusal(words: Tongue.aloud { tracker.failure ?? tr("Nothing is being recorded.") }) }
        let answer = SiriAnswer.finished(run, units: Measuring.units)
        return .result(dialog: IntentDialog(answer), view: SiriCard(answer: answer))
    }
}

extension Siri {
    /// The one that has an outing under way, or one it was closed in the middle of.
    static func outing() throws -> Tracker {
        guard let tracker, tracker.live != nil || tracker.unfinished != nil else { throw SiriRefusal(words: Tongue.aloud { tr("Nothing is being recorded.") }) }
        return tracker
    }
}

extension Tracker {
    /// Finished by voice, and kept, as with the button: an open tracking screen goes on to the summary. One the app was closed
    /// in the middle of is kept as it was then. Nil when it could not be kept.
    func finishFromSiri() -> Run? {
        if let live {
            let run = finish()
            if watched, let run { elsewhere = (live, run) }
            return failure == nil ? run : nil
        }
        guard let u = unfinished else { return nil }
        saveUnfinished()
        return unfinished == nil ? u.run : nil
    }
}

// MARK: Questions

/// "How is my week in Cursive?"
struct MyWeek: AppIntent {
    static let title: LocalizedStringResource = "This week"
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        try await members(); try await unlocked()
        let answer = SiriAnswer.week(Siri.efforts, now: Clock.now, calendar: .current, units: Measuring.units)
        return .result(dialog: IntentDialog(answer), view: SiriCard(answer: answer))
    }
}

/// "What is my streak in Cursive?"
struct MyStreak: AppIntent {
    static let title: LocalizedStringResource = "Day streak"
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        try await members(); try await unlocked()
        let now = Clock.now, answer = SiriAnswer.streak(Streak(Siri.efforts, now: now, calendar: .current), now: now, calendar: .current)
        return .result(dialog: IntentDialog(answer), view: SiriCard(answer: answer))
    }
}

/// "When is the best morning in Cursive?" Only what the phone knows already: a forecast takes longer than Siri waits.
struct BestMorning: AppIntent {
    static let title: LocalizedStringResource = "Best mornings"
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        try await members(); try await unlocked()
        let now = Clock.now
        guard let best = Mornings.best(at: now) else { await open(); throw SiriRefusal(words: Tongue.aloud { tr("No best morning is known yet.") }) }
        let answer = SiriAnswer.morning(best, now: now)
        return .result(dialog: IntentDialog(answer), view: SiriCard(answer: answer))
    }
}

extension Siri { fileprivate static var efforts: [Effort] { tracker?.outings.all().map(\.effort) ?? [] } }
