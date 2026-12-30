import Foundation

/// The sentences to say, for the Siri page. They are read from AppShortcuts.strings, so what stands there is what Siri was taught.
enum SiriWords {
    struct Line: Equatable, Identifiable, Sendable {
        var icon: String, words: String
        var id: String { words }
    }
    private static let app = "Cursive"

    /// “Hey Siri, start a Cursive workout.”
    static func first(_ code: String) -> String {
        let s = sentence("Start a ${applicationName} workout", code)
        return (calls[code] ?? "%@").replacing("%@", with: s.hasPrefix(app) ? s : small(s, code))
    }
    /// Few, one of each sort: a sport, a length, what helps on the way, and what Cursive knows. Shortcuts shows all of them.
    static func lines(_ code: String, units: Units) -> [Line] {
        let far: RunLength = units == .miles ? .miles3 : .km5
        func line(_ icon: String, _ key: String, _ value: String = "") -> Line { Line(icon: icon, words: sentence(key, code, value) + stop(code)) }
        return [line("point.bottomleft.forward.to.point.topright.scurvepath", "Start a ${workoutStyle} in ${applicationName}", "Walk"),
                line("figure.run", "Take me on a ${length} with ${applicationName}", far.key),
                line("pause.circle", "Pause my ${applicationName} workout"),
                line("play.fill", "Resume my ${applicationName} workout"),
                line("sunrise", "Find the best morning with ${applicationName}")]
    }

    private static func sentence(_ key: String, _ code: String, _ value: String = "") -> String {
        let book = Bundle.main.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
        let name = value.isEmpty ? "" : book.localizedString(forKey: value, value: value, table: nil)
        // Within a sentence a name begins small, but not a German noun.
        let inside = code == "de" ? name : small(name, code)
        let s = book.localizedString(forKey: key, value: key, table: "AppShortcuts")
            .replacing("${workoutStyle}", with: inside).replacing("${length}", with: inside).replacing("${applicationName}", with: app)
        return s.prefix(1).uppercased(with: Locale(identifier: code)) + s.dropFirst()
    }
    /// The full stop of the language, as it stands in the sentence above; Thai has none.
    private static func stop(_ code: String) -> String { (calls[code] ?? "%@.").components(separatedBy: "%@")[1].filter { ".。".contains($0) } }
    private static func small(_ s: String, _ code: String) -> String { s.prefix(1).lowercased(with: Locale(identifier: code)) + s.dropFirst() }

    // MARK: The language

    /// Siri listens in the phone's language, whatever the app is set to: the first of the phone's that it speaks. Where it
    /// speaks none of them, iOS has it in English.
    static func code(_ phone: [String]) -> String {
        for p in phone {
            guard let c = Bundle.preferredLocalizations(from: Tongue.all, forPreferences: [p]).first, calls[c] != nil else { continue }
            if Locale.Language(identifier: c).languageCode == Locale.Language(identifier: p).languageCode { return c }
        }
        return "en"
    }
    /// The languages of the phone itself. The app's own list holds only the one chosen in it.
    static var phone: [String] {
        #if DEBUG
        // -AppleLanguages "(de)": a picture of the app on a German phone.
        if ProcessInfo.processInfo.arguments.contains("-AppleLanguages") { return Locale.preferredLanguages }
        #endif
        return UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleLanguages"] as? [String] ?? Locale.preferredLanguages
    }
    /// The languages of the app that Siri speaks, as iOS 27.2 lists them, and how it is called in each.
    static let calls: [String: String] = [
        "en": "“Hey Siri, %@.”", "en-AU": "“Hey Siri, %@.”", "en-CA": "“Hey Siri, %@.”", "en-GB": "“Hey Siri, %@.”", "en-IN": "“Hey Siri, %@.”", "en-PH": "“Hey Siri, %@.”",
        "ar": "“يا Siri، %@.”", "da": "“Hej Siri, %@.”", "de": "„Hey Siri, %@.“", "es": "“Oye Siri, %@.”", "es-419": "“Oye Siri, %@.”", "es-US": "“Oye Siri, %@.”",
        "fi": "”Hei Siri, %@.”", "fr": "«\u{A0}Dis Siri, %@.\u{A0}»", "fr-CA": "«\u{A0}Dis Siri, %@.\u{A0}»", "he": "״היי Siri, %@.״", "it": "“Ehi Siri, %@.”",
        "ja": "“Hey Siri、%@。”", "ko": "“Siri야, %@.”", "ms": "“Hai Siri, %@.”", "nb": "«Hei Siri, %@.»", "nl": "“Hé, Siri, %@.”", "pt-BR": "“E aí Siri, %@.”", "pt-PT": "“Ei Siri, %@.”",
        "ru": "«Привет, Siri, %@.»", "sv": "”Hej Siri, %@.”", "th": "“หวัดดี Siri %@”", "tr": "“Hey Siri, %@.”", "vi": "“Hey Siri, %@.”",
        "zh-Hans": "“嘿 Siri，%@。”", "zh-Hant": "「嘿 Siri，%@。」", "zh-HK": "「喂 Siri，%@。」",
    ]
}
