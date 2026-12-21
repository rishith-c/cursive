import CoreHaptics
import UIKit

/// The five haptics in docs/feel.md, by Core Haptics. Never on scroll, never twice for one action.
@MainActor enum Haptics {
    enum Pattern { case tick, click, rise, stitch, thud }

    private static var engine: CHHapticEngine? = {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics, let e = try? CHHapticEngine() else { return nil }
        e.isAutoShutdownEnabled = true
        e.resetHandler = { try? e.start() }
        return e
    }()
    private static var rising: CHHapticAdvancedPatternPlayer?

    /// One short moment.
    static func play(_ p: Pattern) {
        guard let engine else { return }
        try? engine.start()
        guard let pattern = try? CHHapticPattern(events: events(p), parameters: []), let player = try? engine.makePlayer(with: pattern) else { return }
        try? player.start(atTime: CHHapticTimeImmediate)
        Sound.play(p)
    }

    /// The rise under a press-and-hold: starts soft, grows to full over `seconds`. Stop it when the finger lifts.
    static func startRise(seconds: Double) {
        guard let engine else { return }
        try? engine.start()
        let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: 1), CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.3)],
            relativeTime: 0, duration: seconds)
        let curve = CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
            .init(relativeTime: 0, value: 0.15), .init(relativeTime: seconds, value: 1)], relativeTime: 0)
        guard let pattern = try? CHHapticPattern(events: [event], parameterCurves: [curve]) else { return }
        rising = try? engine.makeAdvancedPlayer(with: pattern)
        try? rising?.start(atTime: CHHapticTimeImmediate)
    }
    static func stopRise() { try? rising?.stop(atTime: CHHapticTimeImmediate); rising = nil }

    static func events(_ p: Pattern) -> [CHHapticEvent] {
        func tap(_ t: Double, _ i: Float, _ s: Float) -> CHHapticEvent {
            CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: i), .init(parameterID: .hapticSharpness, value: s)], relativeTime: t)
        }
        switch p {
        case .tick: return [tap(0, 0.45, 0.9)]
        case .click: return [tap(0, 0.9, 0.7), tap(0.06, 0.35, 0.3)]
        case .rise: return [tap(0, 1, 0.5)]
        case .stitch: return (0..<6).map { tap(Double($0) * 0.09, 0.55, 0.8) }
        case .thud: return [tap(0, 1, 0.1), CHHapticEvent(eventType: .hapticContinuous, parameters: [.init(parameterID: .hapticIntensity, value: 0.4), .init(parameterID: .hapticSharpness, value: 0.05)], relativeTime: 0.02, duration: 0.18)]
        }
    }
}
