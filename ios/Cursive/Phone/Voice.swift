import AVFoundation
import Synchronization

/// Says a workout's cues aloud, also with the screen off and through headphones. What is playing goes quieter while it
/// speaks and comes back after.
final class Voice: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    static let shared = Voice()
    /// The setting. On unless turned off.
    static let key = "spokenCues"
    static var on: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    /// Everything below is touched on this queue only: starting the sound session can take a moment, and the screen
    /// must not wait for it.
    private let queue = DispatchQueue(label: "cursive.voice", qos: .userInitiated)
    private var mouth: AVSpeechSynthesizer?
    /// Sentences not finished yet.
    private var waiting = 0

    func say(_ words: String) {
        guard Self.on, !words.isEmpty else { return }
        // The words are in this language, or in English where the phone cannot speak it.
        let code = Self.speaks(Tongue.code) ? Tongue.code : "en"
        queue.async { [self] in
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
            try? session.setActive(true)
            let mouth = mouth ?? { let m = AVSpeechSynthesizer(); m.delegate = self; self.mouth = m; return m }()
            let line = AVSpeechUtterance(string: words)
            line.voice = Self.voice(code)
            line.postUtteranceDelay = 0.1
            waiting += 1
            mouth.speak(line)
        }
    }
    /// Finish or Pause: nothing said for a workout that stands still.
    func hush() { queue.async { [self] in mouth?.stopSpeaking(at: .word) } }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { over() }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) { over() }
    private func over() {
        queue.async { [self] in
            waiting = max(0, waiting - 1)
            guard waiting == 0 else { return }
            let session = AVAudioSession.sharedInstance()
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            // The small sounds of the buttons go back to obeying the mute switch.
            try? session.setCategory(.ambient, options: [.mixWithOthers])
        }
    }

    /// Whether this phone can say something in a language of ours at all (`Tongue.aloud`).
    static func speaks(_ code: String) -> Bool { AVSpeechSynthesisVoice.speechVoices().contains { one($0.language) == one(code) } }
    private static func one(_ code: String) -> String { let c = Locale.Language(identifier: code).languageCode?.identifier ?? code; return c == "no" ? "nb" : c }
    /// The best voice on this phone for the language of the words: the person's own kind of it when they have one.
    /// Looked for again only when the language changes.
    private static func voice(_ code: String) -> AVSpeechSynthesisVoice? {
        if let k = kept.withLock({ $0[code] }) { return AVSpeechSynthesisVoice(identifier: k) }
        let found = find(code)
        if let found { kept.withLock { $0[code] = found.identifier } }
        return found
    }
    private static let kept = Mutex<[String: String]>([:])
    private static func find(_ code: String) -> AVSpeechSynthesisVoice? {
        let region = Locale.Language(identifier: code).region?.identifier
        // "es-419" and "zh-Hant" name no country a voice has.
        let own = ["es-419": "es-MX", "zh-Hans": "zh-CN", "zh-Hant": "zh-TW", "zh-HK": "zh-HK", "pt-BR": "pt-BR", "en-PH": "en-US"][code]
        let mine = own ?? (region != nil ? code : Locale.preferredLanguages.first { one($0) == one(code) } ?? AVSpeechSynthesisVoice.speechVoices().first { one($0.language) == one(code) && $0.quality == .default }?.language ?? code)
        let all = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == mine && !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice) }
        let best = all.max { $0.quality.rawValue < $1.quality.rawValue }
        // Only a downloaded, better voice wins over the one iOS picks.
        return best.flatMap { $0.quality == .default ? nil : $0 } ?? AVSpeechSynthesisVoice(language: mine) ?? AVSpeechSynthesisVoice.speechVoices().first { one($0.language) == one(code) } ?? AVSpeechSynthesisVoice(language: "en-US")
    }
}
