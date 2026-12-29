import Foundation
import Synchronization

/// What people type in their own language, put into the English words that `Request` and `Wish` read: "5 km laufen" becomes
/// "5 km run". English passes through as it is.
enum Heard {
    typealias Words = [(english: String, typed: String)]

    /// The English word, and what is typed for it. A star stands for any ending: "lauf*".
    private static var words: Words { [
        ("above the clouds", tr("above the clouds, sea of clouds##typed")), ("sunrise", tr("sunrise, dawn##typed")), ("sunset", tr("sunset, dusk, golden hour##typed")),
        ("snow", tr("snow##typed")), ("quiet", tr("quiet, hidden, secret, nobody##typed")), ("hot spring", tr("hot spring, hot springs##typed")),
        ("waterfall", tr("waterfall, waterfalls##typed")), ("swim", tr("swim, swimming##typed")), ("lake", tr("lake##typed")), ("river", tr("river##typed")),
        ("lighthouse", both(.lighthouse)), ("cave", both(.cave)), ("island", both(.island)), ("canyon", both(.canyon)), ("volcano", both(.volcano)), ("bridge", both(.bridge)),
        ("beach", tr("beach, coast, sea, ocean##typed")), ("peak", tr("peak, summit, mountain##typed")), ("view", tr("view, viewpoint, lookout##typed")),
        ("forest", tr("forest, woods, trees##typed")), ("run", tr("run, running, jog##typed")), ("walk", tr("walk, walking, stroll##typed")), ("hike", tr("hike, hiking, trail##typed")),
        ("ride", tr("ride, bike, cycling##typed")), ("park", tr("park, garden##typed")),
        ("easy", tr("easy, short, flat, relaxed##typed")), ("hard", tr("hard, steep, challenging##typed")), ("today", tr("today, now##typed")), ("tonight", tr("tonight, this evening##typed")),
        ("tomorrow", tr("tomorrow##typed")), ("weekend", tr("weekend, Saturday, Sunday##typed")), ("nearby", tr("nearby, near me, close to me##typed")),
        ("30 minutes", tr("half an hour##typed")), ("60 minutes", tr("an hour, one hour##typed")), ("minutes", tr("minutes, minute, min##typed")), ("hours", tr("hours, hour, h##typed")),
        ("miles", tr("miles, mile, mi##typed")), ("km", tr("kilometres, kilometre, kilometers, kilometer, km##typed")),
        ("with friends", tr("with friends##typed")), ("with a friend", tr("with a friend, with my girlfriend, with my boyfriend##typed")),
        // Last: one word for both, as 附近, is "nearby".
        ("near", tr("near, around, close to##typed")),
    ] }

    /// How this language says "near".
    static var near: [String] { tr("near, around, close to##typed").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } }

    /// One of a kind and many of it, as the app's own pages say them.
    private static func both(_ kind: Kind) -> String { "\(kind.noun), \(kind.title)" }

    /// What the lists cannot say, by language: halves ("½" joins the number beside it), two of a thing in one word, the day
    /// after tomorrow, a morning that shares its word with tomorrow. These are not shown, so they are not translated.
    private static let own: [String: Words] = [
        "de": [("1.5", "anderthalb, eineinhalb, einenhalb"), ("2.5", "zweieinhalb"), ("3.5", "dreieinhalb"), ("morning", "am morgen, der morgen, den morgen, jeden morgen, guten morgen, am nächsten morgen")],
        "nl": [("1.5", "anderhalf, anderhalve"), ("2.5", "tweeënhalf, tweeëneenhalf"), ("½ hours", "en een half uur"), ("½", "en een half, en een halve"), ("morning", "de morgen, 's morgens, elke morgen, goede morgen")],
        "sv": [("½ hours", "och en halv timme, och en halv timmes"), ("½", "och en halv")],
        "da": [("1.5", "halvanden, halvandet"), ("½ hours", "og en halv time, og en halv times"), ("½", "og en halv")],
        "nb": [("7", "syv"), ("40", "førti"), ("1.5", "halvannen, halvannet"), ("½ hours", "og en halv time, og en halv times"), ("½", "og en halv")],
        "fi": [("4", "neljän"), ("30", "kolmenkymmenen"), ("1.5", "puolitoista, puolentoista"), ("½ hours", "ja puoli tuntia, ja puolen tunnin"), ("½", "ja puoli")],
        "es": [("½", "y media, y medio"), ("in 2 days", "pasado mañana"), ("morning", "la mañana, las mañanas, cada mañana")],
        "pt": [("½", "e meia, e meio"), ("in 2 days", "depois de amanhã")],
        "ca": [("½", "i mitja, i mig"), ("in 2 days", "demà passat, passat demà")],
        "fr": [("½", "et demie, et demi"), ("in 2 days", "après-demain, après demain")],
        "it": [("½", "e mezza, e mezzo"), ("in 2 days", "dopo domani")],
        "ro": [("2", "două"), ("½", "și jumătate, și jumate")],
        "pl": [("1.5", "półtora, półtorej"), ("½ hours", "i pół godziny"), ("½", "i pół")],
        "cs": [("2", "dvě"), ("1.5", "půldruhé, půldruhého"), ("½ hours", "a půl hodiny"), ("½", "a půl")],
        "sk": [("1.5", "poldruha"), ("½ hours", "a pol hodiny"), ("½", "a pol")],
        "sl": [("1.5", "poldrugo, poldruga"), ("½ hours", "in pol ure"), ("½", "in pol")],
        "hr": [("½ hours", "i pol sata"), ("½", "i pol")],
        "hu": [("2", "két"), ("1.5", "másfél"), ("½ hours", "és fél óra, és fél órás"), ("½", "és fél")],
        "lt": [("6", "šešis"), ("8", "aštuonis"), ("1.5", "pusantro, pusantros"), ("½", "su puse")],
        "el": [("4", "τέσσερις"), ("7", "εφτά"), ("8", "οχτώ"), ("1.5", "μιάμιση, ενάμιση, ενάμισι"), ("2.5", "δυόμισι, δυόμιση"), ("2 hours", "δίωρο, δίωρη"), ("½", "και μισή, και μισό")],
        "ru": [("1.5", "полтора, полторы, полутора"), ("½", "с половиной")],
        "uk": [("1.5", "півтора, півтори"), ("½", "з половиною")],
        "bg": [("½", "и половина")],
        "kk": [("½", "жарым")],
        "tr": [("15", "onbeş"), ("½", "buçuk"), ("in 2 days", "yarından sonra, yarından sonraki gün")],
        "id": [("½ hours", "setengah jam"), ("½", "setengah"), ("in 2 days", "besok lusa")],
        "ms": [("½ hours", "setengah jam"), ("½", "setengah"), ("in 2 days", "esok lusa")],
        "vi": [("½", "rưỡi")],
        "ar": [("2 hours", "ساعتين, ساعتان, لساعتين"), ("2 km", "كيلومترين"), ("2 miles", "ميلين"), ("½", "ونصف, ونص, و نصف, و نص"), ("at", "الساعة"), ("in 2 days", "بعد غد, بعد الغد, بعد بكرة"),
               ("3", "ثلاث"), ("4", "أربع, أربعة"), ("5", "خمس"), ("6", "ست"), ("7", "سبع"), ("8", "ثماني, ثمان"), ("9", "تسع"), ("10", "عشر"), ("20", "عشرين"), ("30", "ثلاثين"), ("40", "أربعين"), ("45", "خمسة وأربعين"), ("50", "خمسين")],
        "he": [("2 hours", "שעתיים, לשעתיים, כשעתיים"), ("½", "וחצי"), ("at", "בשעה")],
        "ur": [("1.5", "ڈیڑھ"), ("2.5", "ڈھائی")], "hi": [("5", "पांच"), ("6", "छह, छः"), ("15", "पंद्रह"), ("1.5", "डेढ़"), ("2.5", "ढाई")], "mr": [("1.5", "दीड"), ("2.5", "अडीच")], "bn": [("1.5", "দেড়"), ("2.5", "আড়াই")],
        "gu": [("1.5", "દોઢ"), ("2.5", "અઢી")], "pa": [("1.5", "ਡੇਢ"), ("2.5", "ਢਾਈ")], "or": [("1.5", "ଦେଢ଼"), ("2.5", "ଅଢ଼େଇ")],
        "ta": [("2", "ரெண்டு"), ("5", "அஞ்சு"), ("1.5", "ஒன்றரை"), ("2.5", "இரண்டரை"), ("in 2 days", "நாளை மறுநாள், நாளை மறுதினம்")], "te": [("1.5", "ఒకటిన్నర"), ("2.5", "రెండున్నర"), ("90 minutes", "గంటన్నర")],
        "kn": [("1.5", "ಒಂದೂವರೆ, ಒಂದುವರೆ"), ("2.5", "ಎರಡೂವರೆ, ಎರಡುವರೆ")], "ml": [("1.5", "ഒന്നര"), ("2.5", "രണ്ടര")],
        "ko": [("hours ½", "시간 반, 시간반"), ("in 2 days", "내일모레, 내일 모레")],
        "ja": [("hours ½", "時間半"), ("km ½", "キロ半"), ("", "十分に, 十分な")],
        "zh": [("½ hours", "个半小时, 個半小時, 个半钟头, 個半鐘頭"), ("hours ½", "小时半, 小時半"), ("km ½", "公里半")],
        "th": [("hours ½", "ชั่วโมงครึ่ง, ชม.ครึ่ง"), ("km ½", "กิโลครึ่ง")],
    ]
    /// A time of day with the word for hours in it: "om 7 uur" is no seven hours.
    private static let clock = ["nl": #"om (\d+) uur"#, "es": #"a las (\d+) ?h(?:oras?)?"#, "pt": #"as (\d+) ?h(?:oras?)?"#, "ca": #"a les (\d+) ?h(?:ores)?"#, "ru": #"в (\d+) час(?:а|ов)?"#, "bg": #"в (\d+) часа?"#,
                                "uk": #"об? (\d+) годин[иі]?"#, "cs": #"v (\d+) hodin[uy]?"#, "sk": #"o (\d+) hodin[eu]?"#, "sl": #"ob (\d+) uri"#, "hr": #"u (\d+) sat[ai]?"#]
    /// The joined little words of Hebrew and Arabic: "in the", "to", "and".
    private static let joined = ["he": "[ובהלמשכ]{0,3}", "ar": "[وف]?(?:[بك]?ال|لل|[بلك])?"]
    /// Number words where nothing divides them from the next word.
    private static let numerals = ["zh": "[〇一二三四五六七八九十百两兩]+", "ja": "[〇一二三四五六七八九十百]+", "th": "(?:หนึ่ง|เอ็ด|สอง|ยี่|สาม|สี่|ห้า|หก|เจ็ด|แปด|เก้า|สิบ|ร้อย)+"]
    /// Letters typed one for another once accents are gone, and signs that nobody sees.
    private static let alike: [Unicode.Scalar: Unicode.Scalar] = ["ı": "i", "ł": "l", "ø": "o", "’": "'", "ʼ": "'", "׳": "'", "״": "\"", "ى": "ي", "ة": "ه", "٫": "."]
    private static let unseen: Set<Unicode.Scalar> = ["٬", "ـ", "\u{AD}", "\u{200B}", "\u{200C}", "\u{200D}"]

    static func inEnglish(_ sentence: String) -> String {
        let code = Tongue.code
        if code.hasPrefix("en") { return sentence }
        if let known = last.withLock({ $0.code == code && $0.typed == sentence ? $0.english : nil }) { return known }
        let english = inEnglish(sentence, words, code: code)
        last.withLock { $0 = (code, sentence, english) }
        return english
    }
    /// Each letter typed is read four times: for a workout, for a wish, for its place and for a name.
    private static let last = Mutex((code: "", typed: "", english: ""))
    static func inEnglish(_ sentence: String, _ words: Words, code: String) -> String {
        let locale = Locale(identifier: code), base = String(code.prefix { $0 != "-" })
        // Accents are often left out; in Indian script the marks are letters, and in Vietnamese để is not dễ once somebody writes them.
        let marked = base == "vi" && sentence != sentence.folding(options: .diacriticInsensitive, locale: locale)
        let script = Locale.Language(identifier: code).script?.identifier ?? "Latn"
        let bare = !marked && ["Latn", "Cyrl", "Grek"].contains(script), dotted = ["Arab", "Hebr"].contains(script)
        func plain(_ s: String) -> String {
            let t = s.folding(options: bare ? [.diacriticInsensitive, .caseInsensitive, .widthInsensitive] : [.caseInsensitive, .widthInsensitive], locale: locale)
            // Vowel signs and the hamza on a letter: folding leaves them in Arabic.
            let letters = (dotted ? t.decomposedStringWithCanonicalMapping : t.precomposedStringWithCanonicalMapping).unicodeScalars.filter { !unseen.contains($0) && !(dotted && $0.properties.generalCategory == .nonspacingMark) }
            return String(String.UnicodeScalarView(letters.map { c in
                c.properties.numericType == .decimal ? Unicode.Scalar(UInt8(48 + Int(c.properties.numericValue ?? 0))) : alike[c] ?? c
            }))
        }
        var s = plain(sentence)
        func swap(_ pattern: String, _ new: String) { s = s.replacingOccurrences(of: pattern, with: new, options: .regularExpression) }
        // "10.000" and "2,5", or "10,000" and "2.5".
        swap((locale.decimalSeparator == "," ? #"(\d)\."# : #"(\d),"#) + #"(\d{3})(?!\d)"#, "$1$2")
        swap(#"(\d),(\d)"#, "$1.$2")
        swap(#"(?<!\d)(\d{1,3}) 000(?!\d)"#, "$1000")
        if let clock = clock[base] { swap("(?<![\\p{L}\\d])\(clock)(?![\\p{L}\\d])", "at $1") }

        var days = Calendar(identifier: .gregorian)
        days.locale = locale
        let week = base == "zh" ? zip(days.weekdaySymbols, days.shortWeekdaySymbols).map { "\($0), \($1)" } : days.weekdaySymbols
        // The days go before the list for the weekend, which names two of them too.
        let all = (own[base] ?? []) + zip(["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"], week).map { (english: $0, typed: $1) } + words
        let units = Set(all.indices.filter { i in ["½", "hours", "60 minutes", "minutes", "miles", "km"].contains { all[i].english.hasPrefix($0) } })
        func mark(_ i: Int) -> String { String(UnicodeScalar(0xE000 + i)!) }
        // The longest first, and what is found is set aside: "sea of clouds" is not the sea.
        let found = all.enumerated().flatMap { i, w in w.typed.split(separator: ",").map { typed in
            let word = plain(typed.trimmingCharacters(in: .whitespaces)), stem = word.hasSuffix("*")
            return (i: i, word: stem ? String(word.dropLast()) : word, stem: stem)
        } }.enumerated().filter { !$1.word.isEmpty }.sorted { ($1.element.word.count, $0.offset) < ($0.element.word.count, $1.offset) }.map(\.element)
        for (i, word, stem) in found where s.range(of: word, options: .literal) != nil {
            swap(pattern(word, stem, unit: units.contains(i), base), mark(i))
        }
        // "Zwei Stunden", 两小时: a number word counts before a unit.
        let count = NumberFormatter()
        count.locale = locale; count.numberStyle = .spellOut
        lazy var spelled = Dictionary((1...60).compactMap { n in count.string(from: n as NSNumber).map { (plain($0), n) } }, uniquingKeysWith: { a, _ in a })
        let before = numerals[base].map { "(\($0))[个個]? ?" } ?? "(?<![\\p{L}\\p{M}])([\\p{L}\\p{M}][\\p{L}\\p{M}'-]*(?: [\\p{L}\\p{M}][\\p{L}\\p{M}'-]*){0,2}) ?"
        if let any = try? NSRegularExpression(pattern: before + "(?=[\(units.sorted().map(mark).joined())])") {
            for m in any.matches(in: s, range: NSRange(s.startIndex..., in: s)).reversed() {
                guard let whole = Range(m.range, in: s), let r = Range(m.range(at: 1), in: s) else { continue }
                let said = s[r].split(separator: " ")
                if numerals[base] != nil, count.number(from: String(s[r])) == nil, spelled[String(s[r])] == nil { s.replaceSubrange(whole, with: ""); continue }
                for n in said.indices {
                    let word = said[n...].joined(separator: " ")
                    guard let v = count.number(from: word)?.intValue ?? spelled[word] else { continue }
                    s.replaceSubrange(whole, with: (said[..<n] + [" \(v) "]).joined(separator: " "))
                    break
                }
            }
        }
        // What is not understood stays as it was typed: "Málaga" is a name.
        for typed in Set(sentence.split { !$0.isLetter }.map(String.init)) where plain(typed) != typed {
            swap("(?<!\\p{L})\(NSRegularExpression.escapedPattern(for: plain(typed)))(?!\\p{L})", typed)
        }
        for (i, w) in all.enumerated() { s = s.replacingOccurrences(of: mark(i), with: " \(w.english) ") }
        s = s.split(separator: " ").joined(separator: " ")
        let day = "(?:weekend|(?:sun|mon|tues|wednes|thurs|fri|satur)day)"
        for (p, r) in [(#"(?<![\d.])(\d+(?:\.\d+)?) 60 minutes"#, "$1 hours"), ("60 minutes ½", "90 minutes"), (#"(?<![\d.])(\d+) ?½ (hours|miles|km)"#, "$1.5 $2"), (#"(?<![\d.])(\d+) (hours|miles|km) ½"#, "$1.5 $2"),
                       ("½ hours", "30 minutes"), ("(hours|miles|km) ½", "1.5 $1"), (" ?½", ""),
                       // "Montag Morgen"; and the evening of another day is not tonight.
                       ("\\b(\(day)) tomorrow", "$1 morning"), ("(?s)^(?=.*\\b(?:tomorrow|\(day)))(.*)tonight", "$1evening")] { swap(p, r) }
        return s
    }

    /// Where a word may stand in a sentence.
    private static func pattern(_ word: String, _ stem: Bool, unit: Bool, _ base: String) -> String {
        let exact = NSRegularExpression.escapedPattern(for: word)
        if ["ja", "zh", "th"].contains(base) {
            // No spaces there: a word is found anywhere, but "km" and ラン not inside a longer one, and 山 not in 岡山.
            let edge = word.contains { $0.isASCII && $0.isLetter } ? "[a-z]" : word == "ラン" ? "[ァ-ヺー]" : base == "ja" && word.count == 1 && !unit ? "\\p{Han}" : nil
            return edge.map { "(?<!\($0))\(exact)(?!\($0))" } ?? exact
        }
        // A number may stand right before a unit: "5km", 두시간.
        let start = base == "ko" && unit ? "(?:(?<![\\p{L}\\p{M}])|(?<=[한두세네섯곱덟홉열물무일이삼사오육칠팔구십백]))" : "(?<![\\p{L}\\p{M}])" + (unit || word.count < 3 ? "" : joined[base] ?? "")
        return start + exact + (stem ? "[\\p{L}\\p{M}']*" : "") + (word.hasSuffix("'") ? "" : "(?![\\p{L}\\p{M}])")
    }
}
