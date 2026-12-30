import Foundation
import Synchronization

/// The language Cursive speaks: one of those iOS itself comes in. Every text people read goes through `tr`, so a choice
/// counts at once, without starting again. It is kept where iOS keeps the language of one app (Settings, Apps, Cursive).
enum Tongue {
    /// Every language of iOS 27, by the name of its folder.
    static let all = ["en", "en-AU", "en-CA", "en-GB", "en-IN", "en-PH", "ar", "bg", "bn", "ca", "cs", "da", "de", "el", "es", "es-419", "es-US",
                      "fi", "fr", "fr-CA", "gu", "he", "hi", "hr", "hu", "id", "it", "ja", "kk", "kn", "ko", "lt", "ml", "mr", "ms", "nb", "nl", "or", "pa",
                      "pl", "pt-BR", "pt-PT", "ro", "ru", "sk", "sl", "sv", "ta", "te", "th", "tr", "uk", "ur", "vi", "zh-Hans", "zh-Hant", "zh-HK"]

    private struct Now: Sendable { var code: String, bundle: Bundle, locale: Locale }
    /// Where the texts are: the app's own folder. A card on the Lock Screen is a small program inside the app, and reads the app's.
    private static let home: Bundle = {
        let own = Bundle.main.bundleURL
        return own.pathExtension == "appex" ? Bundle(url: own.deletingLastPathComponent().deletingLastPathComponent()) ?? .main : .main
    }()
    private static let now = Mutex(made(Bundle.main.preferredLocalizations.first ?? "en"))
    /// Another language for a few words only: see `aloud`.
    @TaskLocal private static var other: Now?
    private static var here: Now { other ?? now.withLock { $0 } }

    static var code: String { here.code }
    /// For dates and numbers: the words of the language, and the region, clock and units this phone is set to.
    static var locale: Locale { here.locale }
    static var rightToLeft: Bool { Locale.Language(identifier: code).characterDirection == .rightToLeft }
    /// Whether Manrope and Inter have its letters. Other scripts are set in the system's own font, without tight letters.
    static var latin: Bool { ["Latn", "Cyrl", "Grek"].contains(Locale.Language(identifier: code).script?.identifier ?? "Latn") }

    /// Between words that stand side by side: "Easy, 2 of 6".
    static var comma: String { switch code.prefix(2) { case "ar", "ur": "، "; case "ja", "zh": "、"; default: ", " } }
    /// Between a day and its time: "Wed, 7:25 AM". Chinese, Japanese, Korean and Thai have only a space there.
    static var beforeTime: String { ["ja", "zh", "ko", "th"].contains(String(code.prefix(2))) ? " " : comma }

    /// From now on, and the next time the app opens.
    static func choose(_ code: String) {
        use(code)
        UserDefaults.standard.set([code], forKey: "AppleLanguages")
    }
    /// Only here and now: a card on the Lock Screen is drawn by another program, which is told the language.
    static func use(_ code: String) { if code != self.code { let new = made(code); now.withLock { $0 = new } } }
    /// The units of a length: this phone's, until the app says what was chosen (`Measuring`). A card on the Lock Screen keeps
    /// the phone's: its lengths are written in the app.
    nonisolated(unsafe) static var system: @Sendable () -> Locale.MeasurementSystem = { Locale.current.measurementSystem }
    /// Made again after they changed.
    static func refresh() { let new = made(now.withLock { $0.code }); now.withLock { $0 = new } }

    /// Its name in its own language: "Deutsch", "Español (Latinoamérica)".
    static func name(_ code: String) -> String {
        let own = Locale(identifier: code), name = own.localizedString(forIdentifier: code) ?? code
        return name.prefix(1).uppercased(with: own) + name.dropFirst()
    }

    /// Words made to be spoken. Where the phone has no voice for the language they are made in English.
    static func aloud(_ words: () -> String) -> String { speaks(code) ? words() : $other.withValue(made("en"), operation: words) }
    /// Asked once per language; the app sets it (`Voice`), a watch and a card never speak.
    nonisolated(unsafe) static var speaks: @Sendable (String) -> Bool = { _ in true }

    /// A text made before the choice, or kept with a plan: its words in the language of now, if it is one of ours.
    static func known(_ english: String) -> String { here.bundle.localizedString(forKey: english, value: english, table: nil) }

    fileprivate static func words(_ key: String.LocalizationValue) -> String {
        let h = here, said = String(localized: key, bundle: h.bundle, locale: h.locale)
        // Two meanings of one English word are two keys: "Walk##the way on foot".
        return said.range(of: "##").map { String(said[..<$0.lowerBound]) } ?? said
    }

    private static func made(_ code: String) -> Now {
        let bundle = home.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)) ?? home
        let own = code == Bundle.main.preferredLocalizations.first && Locale.current.numberingSystem.identifier == "latn", system = system()
        // The phone's own language: everything as iOS has it.
        if own, system == Locale.current.measurementSystem { return Now(code: code, bundle: bundle, locale: .current) }
        var c = own ? Locale.Components(locale: .current) : Locale.Components(identifier: code)
        c.region = Locale.current.region
        c.hourCycle = Locale.current.hourCycle
        c.measurementSystem = system
        c.firstDayOfWeek = Locale.current.firstDayOfWeek
        // One kind of digits everywhere: big numbers on a run are drawn without a language.
        c.numberingSystem = Locale.NumberingSystem("latn")
        return Now(code: code, bundle: bundle, locale: Locale(components: c))
    }
}

/// A text people read, in their language. The English words are its key (Resources/Languages).
func tr(_ words: String.LocalizationValue) -> String { Tongue.words(words) }

// Dates and numbers follow the language chosen here, not the one the phone started the app in. A style that already
// has a language of its own (a file, a price from the App Store, a test) keeps it.
extension Date {
    func formatted(_ style: Date.FormatStyle) -> String { (style.locale == .autoupdatingCurrent ? style.locale(Tongue.locale) : style).format(self) }
    func formatted(date: Date.FormatStyle.DateStyle, time: Date.FormatStyle.TimeStyle) -> String { Date.FormatStyle(date: date, time: time, locale: Tongue.locale).format(self) }
}
extension Range where Bound == Date {
    func formatted(_ style: Date.IntervalFormatStyle) -> String { (style.locale == .autoupdatingCurrent ? style.locale(Tongue.locale) : style).format(self) }
}
extension BinaryInteger { func formatted() -> String { IntegerFormatStyle<Self>(locale: Tongue.locale).format(self) } }
extension Double {
    func formatted() -> String { FloatingPointFormatStyle<Double>(locale: Tongue.locale).format(self) }
    func formatted(_ style: FloatingPointFormatStyle<Double>) -> String { (style.locale == .autoupdatingCurrent ? style.locale(Tongue.locale) : style).format(self) }
}
extension Duration {
    func formatted(_ style: Duration.UnitsFormatStyle) -> String { (style.locale == .autoupdatingCurrent ? style.locale(Tongue.locale) : style).format(self) }
}
extension Measurement where UnitType: Dimension {
    func formatted(_ style: Measurement<UnitType>.FormatStyle) -> String { (style.locale == .autoupdatingCurrent ? style.locale(Tongue.locale) : style).format(self) }
}
extension Array where Element == String {
    /// "Maya, Eli and Sam".
    var listed: String { formatted(.list(type: .and).locale(Tongue.locale)) }
}
