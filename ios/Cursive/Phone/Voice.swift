import AVFoundation
import Speech

/// Turns speech into text on the phone. Audio is never stored.
@MainActor @Observable final class Ear {
    private(set) var words = ""
    private(set) var level = 0.0          // 0 to 1, moves the orb
    private(set) var problem: String?
    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var analyzer: SpeechAnalyzer?
    @ObservationIgnored private var reader: Task<Void, Never>?
    @ObservationIgnored private var feed: AsyncStream<AnalyzerInput>.Continuation?
    @ObservationIgnored private var settled = ""
    @ObservationIgnored private var wanted = false

    func start() async {
        guard !wanted else { return }
        wanted = true
        words = ""; settled = ""; problem = nil
        do {
            guard await AVAudioApplication.requestRecordPermission() else { return fail("The microphone is off. You can type instead.") }
            guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: .current) else { return fail("Speech is not available in your language yet. You can type instead.") }
            let transcriber = DictationTranscriber(locale: locale, preset: .progressiveShortDictation)
            if let missing = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) { try await missing.downloadAndInstall() }
            guard wanted else { return }          // let go while the permission was on screen

            try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.duckOthers, .defaultToSpeaker, .allowBluetoothHFP])
            try AVAudioSession.sharedInstance().setActive(true)
            let engine = AVAudioEngine(), analyzer = SpeechAnalyzer(modules: [transcriber])
            let (input, feed) = AsyncStream.makeStream(of: AnalyzerInput.self)
            let converter = Converter(try await AnalyzerInputConverter.converter(compatibleWith: [transcriber]))
            Self.tap(engine, converter, feed) { [weak self] v in Task { @MainActor in self?.level = v } }
            reader = Task { [weak self] in
                do {
                    for try await r in transcriber.results {
                        guard let self else { return }
                        let text = String(r.text.characters)
                        if r.isFinal { self.settled += text; self.words = self.settled } else { self.words = self.settled + text }
                    }
                } catch { self?.problem = "I could not hear that. Try again, or type." }
            }
            try await analyzer.start(inputSequence: input)
            engine.prepare(); try engine.start()
            (self.engine, self.analyzer, self.feed) = (engine, analyzer, feed)
            if !wanted { _ = await stop() }
        } catch { fail("I could not start listening. You can type instead.") }
    }

    /// Ends listening and returns everything that was heard.
    func stop() async -> String {
        wanted = false
        level = 0
        guard let engine else { return words }
        self.engine = nil
        engine.inputNode.removeTap(onBus: 0); engine.stop()
        feed?.finish()
        try? await analyzer?.finalizeAndFinishThroughEndOfInput()
        await reader?.value
        analyzer = nil; reader = nil; feed = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return words.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func fail(_ text: String) { problem = text; wanted = false }

    /// Used only on the audio thread.
    private struct Converter: @unchecked Sendable {
        let it: AnalyzerInputConverter
        init(_ c: AnalyzerInputConverter) { it = c }
    }
    nonisolated private static func tap(_ engine: AVAudioEngine, _ converter: Converter, _ feed: AsyncStream<AnalyzerInput>.Continuation, level: @escaping @Sendable (Double) -> Void) {
        engine.inputNode.installTap(onBus: 0, bufferSize: 2048, format: nil) { buffer, time in
            for input in (try? converter.it.convert(buffer, at: time)) ?? [] { feed.yield(input) }
            guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            var sum: Float = 0
            for i in 0..<Int(buffer.frameLength) { sum += data[i] * data[i] }
            let decibels = 10 * log10(Double(sum) / Double(buffer.frameLength) + 1e-9)
            level(min(1, max(0, (decibels + 50) / 40)))
        }
    }
}

/// Speaks one sentence over whatever is playing.
@MainActor final class Mouth: NSObject, AVSpeechSynthesizerDelegate {
    private let voice = AVSpeechSynthesizer()
    override init() { super.init(); voice.delegate = self }
    func say(_ text: String) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .voicePrompt, options: .duckOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
        voice.speak(AVSpeechUtterance(string: text))
    }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
