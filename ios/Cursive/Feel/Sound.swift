import AVFoundation
import Foundation

/// Real recorded sounds only (docs/feel.md): twelve takes of each, one picked at random per tap, quiet, silent with the
/// mute switch (the ambient audio session obeys it) and off with the Settings switch. No audio ships yet: Rishith supplies
/// the recordings, named Sounds/<pattern>-01.caf to -12.caf in the app bundle. Until then every call is silent.
@MainActor enum Sound {
    static let takes = 12
    static let volume: Float = 0.35
    /// The Settings switch.
    static var on: Bool {
        get { UserDefaults.standard.object(forKey: "sounds") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "sounds") }
    }
    /// There is something to hear in this build: without a recording Settings shows no switch for it.
    static let any = !(Bundle.main.urls(forResourcesWithExtension: "caf", subdirectory: "Sounds") ?? []).isEmpty
    private static var players: [String: [AVAudioPlayer]] = [:]
    private static var ready = false

    static func play(_ p: Haptics.Pattern) {
        guard on else { return }
        if !ready { try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers]); ready = true }
        let name = "\(p)"
        if players[name] == nil { players[name] = files(name).compactMap { try? AVAudioPlayer(contentsOf: $0) } }
        guard let player = players[name]?.randomElement() else { return }
        player.volume = volume
        player.currentTime = 0
        player.play()
    }

    /// The takes of one sound that are in the bundle.
    static func files(_ name: String, bundle: Bundle = .main) -> [URL] {
        (1...takes).compactMap { bundle.url(forResource: String(format: "%@-%02d", name, $0), withExtension: "caf", subdirectory: "Sounds") }
    }
}
