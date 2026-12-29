import ActivityKit
import AppIntents
import Foundation

/// What the Lock Screen and the Dynamic Island are told about the outing being recorded (A20, option 1). In the app and in
/// its widget extension. iOS takes at most 4 KB of it, and it never leaves the phone.
struct OutingActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// `done`: a workout with no place has reached what it was for. It goes on until it is finished.
        enum Mode: String, Codable { case going, resting, paused, lost, arrived, done }
        var mode: Mode
        /// "1.82", as the app shows it. Nil before the first GPS reading.
        var distance: String?
        var unit: String
        /// Moving seconds, and when they were read: while going, the clock runs on from there by itself.
        var moving: Double, read: Date
        /// Finish was tapped once; it wants a second tap.
        var sure = false
        /// The step of a workout under way ("Fast · 3 of 6"), when it ends if it is timed and running, else what is left of
        /// it ("0.25 mi"), and the one after it ("Easy · 1 min").
        var step: String?
        var ends: Date?
        var left: String?
        var next: String?
        /// A picture of the land, and on it the recorded way and the planned one: two bytes a point, 0 to 255 across and down.
        var land: Data?
        var way = Data(), planned = Data()
    }
    var place: String, kind: String
    /// The language of the app: the card is drawn by another program, which asks `Tongue` for its own words.
    var tongue: String = "en"

    /// Without news for this long the app was closed: the card then says so and stops its clock.
    static let silence = 60.0
}

/// Taps on the card. iOS runs these in the app, which sets what they do; in the extension they do nothing.
@MainActor enum OutingControl {
    /// True when it has to be done again with the app on screen.
    static var pause: @MainActor @Sendable (_ on: Bool) -> Bool = { _ in false }
    /// True when "Tap again" went up on the card of an outing on disk: nothing in the app takes it down again.
    static var finish: @MainActor @Sendable (_ sure: Bool) -> Bool = { _ in false }
    static var calm: @MainActor @Sendable () -> Void = {}
}

struct PauseOuting: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause or resume the outing"
    static let isDiscoverable = false
    /// What the button said, so a late second tap does not undo the first.
    @Parameter(title: "Pause") var on: Bool
    init() {}
    init(on: Bool) { self.on = on }
    /// Resume after iOS ended the app may need it on screen, to start the GPS.
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    func perform() async throws -> some IntentResult {
        if await OutingControl.pause(on) {
            try await continueInForeground(alwaysConfirm: false)
            _ = await OutingControl.pause(on)
        }
        return .result()
    }
}

struct FinishOuting: LiveActivityIntent {
    static let title: LocalizedStringResource = "Finish the outing"
    static let isDiscoverable = false
    @Parameter(title: "Sure") var sure: Bool
    init() {}
    init(sure: Bool) { self.sure = sure }
    func perform() async throws -> some IntentResult {
        // The app iOS started for the tap may be suspended as soon as this returns, so the wait to take "Tap again"
        // down again happens here.
        if await OutingControl.finish(sure) { try? await Task.sleep(for: .seconds(5)); await OutingControl.calm() }
        return .result()
    }
}
