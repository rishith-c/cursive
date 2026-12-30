import XCTest
@testable import Cursive

/// What Siri says, made from given outings; the lengths it knows by name; and its sentences, the same ones in every language.
@MainActor final class SiriTests: XCTestCase {
    private var before = "en"
    override func setUp() async throws { before = Tongue.code; Tongue.use("en") }
    override func tearDown() async throws { Tongue.use(before) }

    private let here: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Los_Angeles")!; c.firstWeekday = 1; return c }()
    /// December 2026; the 29th is a Tuesday, and the week began on the 27th.
    private func at(_ day: Int, _ hour: Int = 8, _ minute: Int = 0) -> Date { here.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))! }
    private var now: Date { at(29, 12) }
    private func out(_ start: Date, _ minutes: Double = 30, _ metres: Double = 4_000, _ kind: OutingKind = .run) -> Effort {
        Effort(id: UUID(), start: start, end: start + minutes * 60, kind: kind, moving: minutes * 60, metres: metres)
    }
    private func same(_ a: SiriAnswer, _ said: String, title: String, number: String, under: String, line: UInt = #line) {
        for (got, should) in [(a.said, said), (a.title, title), (a.number, number), (a.under, under)] { XCTAssertEqual(got.anywhere, should.anywhere, line: line) }
    }

    // MARK: Starting

    func testALengthIsAnAim() {
        XCTAssertEqual(RunLength.miles3.workout, Workout(kind: .run, aim: .distance(3 * 1_609.344))); XCTAssertEqual(RunLength.km5.workout, Workout(kind: .run, aim: .distance(5_000)))
        XCTAssertEqual(RunLength.allCases.map { ($0.metres / 100).rounded() / 10 }, [1.6, 3.2, 4.8, 8, 16.1, 1, 2, 3, 5, 10])
        // The name says the length: a slip in one of the ten would send somebody the wrong way.
        for l in RunLength.allCases {
            let n = Double(l.key.prefix { $0.isNumber }) ?? 0
            XCTAssertEqual(l.metres, n * (l.key.contains("mile") ? 1_609.344 : 1_000), accuracy: 0.001, l.key); XCTAssertTrue(l.key.hasSuffix(" run"), l.key)
        }
    }
    /// Red until the eight new names are in the language files (words/units-runs.json): Siri takes them from there, and would
    /// listen for the English ones.
    func testEveryLanguageNamesTheLengths() throws {
        var missing: Set<String> = [], double: [String] = []
        for code in Tongue.all {
            let book = try XCTUnwrap(Bundle.main.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)), code)
            // With an empty value a missing name would come back as its English key, and nothing would be missing.
            let names = RunLength.allCases.map { book.localizedString(forKey: $0.key, value: "?", table: nil) }
            for (length, name) in zip(RunLength.allCases, names) where name == "?" { missing.insert("\(code) \(length.key)") }
            // Two of one name would be one length to Siri.
            let there = names.filter { $0 != "?" }
            if Set(there).count < there.count { double.append(code) }
        }
        XCTAssertTrue(missing.isEmpty, "\(missing.count) names are missing: \(missing.sorted().prefix(4))"); XCTAssertEqual(double, [])
    }
    func testAgainIsTheSportOfLastTime() throws {
        let name = "siri-test", store = try XCTUnwrap(UserDefaults(suiteName: name)); defer { store.removePersistentDomain(forName: name) }
        XCTAssertEqual(Workout.again(store), Workout(kind: .run), "the first time")
        store.set("hike", forKey: "sport"); XCTAssertEqual(Workout.again(store), Workout(kind: .hike))
        store.set("chess", forKey: "sport"); XCTAssertEqual(Workout.again(store).kind, .run)
    }

    // MARK: Answers

    func testTheWeek() {
        // Saturday was last week, and half a minute at the door counts nowhere.
        let all = [out(at(26), 50, 9_000), out(at(27), 41, 3_200, .walk), out(at(28), 28, 4_990), out(at(29, 7), 61, 5_400, .hike), out(at(29, 6), 0.5, 100)]
        let miles = SiriAnswer.week(all, now: now, calendar: here, units: .miles)
        same(miles, "This week: 3 outings, 2 hours 10 minutes, and 8.4 miles.", title: "This week", number: "8.4 mi", under: "3 outings · 2 hr 10 min")
        XCTAssertEqual(SiriAnswer.week(all, now: now, calendar: here, units: .kilometres).number.anywhere, "13.6 km")
        XCTAssertEqual(SiriAnswer.week([all[2]], now: now, calendar: here, units: .miles).said.anywhere, "This week: 1 outing, 28 minutes, and 3.1 miles.".anywhere)
    }
    /// Nothing is made up: no distance where none was measured, and no numbers for an empty week.
    func testAWeekWithoutADistanceOrWithoutAnything() {
        let indoors = SiriAnswer.week([out(at(28), 30, 0)], now: now, calendar: here, units: .miles)
        same(indoors, "This week: 1 outing and 30 minutes.", title: "This week", number: "30 min", under: "1 outing")
        let none = SiriAnswer.week([out(at(26))], now: now, calendar: here, units: .miles)
        same(none, "No outings this week", title: "This week", number: "0", under: "No outings this week")
    }
    func testTheStreak() {
        func streak(_ days: Int...) -> SiriAnswer { .streak(Streak(days.map { out(at($0)) }, now: now, calendar: here), now: now, calendar: here) }
        same(streak(27, 28, 29), "Day streak: 3 days.", title: "Day streak", number: "3", under: Streak.rule)
        XCTAssertEqual(streak(29).said, "Day streak: 1 day.")
        XCTAssertEqual(streak(24, 25, 26).said, "Day streak: 3 days. Go out today to keep it.", "its last day"); XCTAssertEqual(streak(24, 25, 26).under, "Go out today to keep it.")
        XCTAssertEqual(streak(10, 11, 12, 13, 28).under, "Best 4")
        XCTAssertEqual(streak(20).number, "0", "it has ended"); XCTAssertEqual(streak().said, "No streak yet. An outing starts one.")
    }
    func testTheBestMorning() {
        func morning(_ time: Date, _ sight: BestMornings.Sight, poor: Bool = false) -> SiriAnswer {
            let peak = Gem(candidate: Candidate(id: "peak", name: "Mission Peak", kind: .peak, metres: 0, latitude: 10, longitude: -150))
            return .morning(Mornings.Best(morning: BestMornings.Morning(gem: peak, date: time, event: .sunrise, sight: sight, score: 1, reason: "Mostly cloudy"), zone: here.timeZone, poor: poor), now: now)
        }
        let good = morning(at(30, 7, 22), .clear)
        same(good, "Tomorrow, 7:22 AM. Mission Peak. Clear sky.", title: "Best mornings", number: "Tomorrow, 7:22 AM", under: "Mission Peak · Clear sky")
        // The least bad of a grey week is not sold as a good one.
        XCTAssertEqual(morning(at(30, 7, 22), .none, poor: true).said.anywhere, "Tomorrow, 7:22 AM. Mission Peak. Least cloudy.".anywhere)
    }
    func testFinished() {
        func run(_ metres: Double, _ seconds: Double) -> Run {
            func sample(_ t: Double, _ d: Double) -> Sample { Sample(t: t, d: d, climb: nil, height: nil, heart: nil, point: nil, at: t) }
            return Run(start: now, mode: "run", name: "Morning run", samples: [sample(0, 0), sample(seconds, metres)])
        }
        same(.finished(run(4_990, 1_702), units: .miles), "Workout complete. 3.1 miles and 28 minutes.", title: "Workout complete", number: "3.1 mi", under: "28 min")
        XCTAssertEqual(SiriAnswer.finished(run(0, 1_800), units: .miles).said, "Workout complete. 30 minutes.")
        XCTAssertEqual(SiriAnswer.finished(run(100, 45), units: .miles).said, "Workout complete. 100 meters and 45 seconds.")
    }
    /// Whole sentences in every language, with no hole left open and no code to be read out.
    func testTheAnswersInEveryLanguage() {
        for code in Tongue.all {
            Tongue.use(code)
            let all = [out(at(27)), out(at(28)), out(at(29))]
            for a in [SiriAnswer.week(all, now: now, calendar: here, units: .kilometres), .streak(Streak(all, now: now, calendar: here), now: now, calendar: here)] {
                for s in [a.said, a.title, a.number, a.under] { XCTAssertFalse(s.isEmpty || s.contains("%") || s.contains("##"), "\(code): \(a)") }
            }
        }
    }

    // MARK: Sentences

    private func holes(_ s: String) -> [String] { s.matches(of: /\$\{\w+\}/).map { String($0.0) }.sorted() }
    /// Each sentence of the code stands in each language, once, with the app's name and the same sport or length in it. Siri
    /// takes no sentence without the name, more than one value in none, and ten shortcuts of an app at most.
    func testEverySentenceInEveryLanguage() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Cursive/Phone/Shortcuts.swift")
        let source = try String(contentsOf: file, encoding: .utf8)
        let said = source.matches(of: /phrases: \[([^\]]*)\]/).flatMap { $0.1.matches(of: /"((?:\\\([^)]*\)|[^"\\])+)"/).map { String($0.1) } }
            .map { $0.replacing("\\(.applicationName)", with: "${applicationName}").replacing(/\\\(\\\.\$(\w+)\)/) { "${\($0.1)}" } }
        XCTAssertEqual(said.count, 22); XCTAssertEqual(Set(said).count, said.count)
        XCTAssertTrue((1...10).contains(source.matches(of: /AppShortcut\(intent:/).count))
        for s in said { XCTAssertEqual(holes(s).filter { $0 == "${applicationName}" }.count, 1, s); XCTAssertLessThanOrEqual(holes(s).count, 2, s) }
        for code in Tongue.all {
            let folder = try XCTUnwrap(Bundle.main.url(forResource: code, withExtension: "lproj"))
            let book = try XCTUnwrap(NSDictionary(contentsOf: folder.appending(path: "AppShortcuts.strings")) as? [String: String], code)
            XCTAssertEqual(Set(book.keys), Set(said), code)
            XCTAssertEqual(Set(book.values).count, book.count, "\(code) says the same twice")
            for (key, text) in book { XCTAssertEqual(holes(text), holes(key), "\(code): \(text)") }
        }
    }
    func testThePageSaysWhatSiriWasTaught() {
        XCTAssertEqual(SiriWords.first("en"), "“Hey Siri, start a Cursive workout.”"); XCTAssertEqual(SiriWords.first("de"), "„Hey Siri, starte ein Cursive-Training.“")
        XCTAssertEqual(SiriWords.first("tr"), "“Hey Siri, Cursive antrenmanı başlat.”", "the name stays as it is written")
        XCTAssertEqual(SiriWords.lines("en", units: .miles).map(\.words), ["Start a walk in Cursive.", "Take me on a 3 mile run with Cursive.", "Pause my Cursive workout.", "Resume my Cursive workout.", "Find the best morning with Cursive."])
        XCTAssertEqual(SiriWords.lines("de", units: .kilometres).map(\.words).prefix(2), ["Starte einen Spaziergang in Cursive.", "Ich will mit Cursive 5 km laufen."])
        XCTAssertEqual(SiriWords.lines("ja", units: .kilometres).map(\.words)[2], "Cursiveのワークアウトを一時停止して。"); XCTAssertEqual(SiriWords.lines("th", units: .kilometres).map(\.words)[0], "เริ่มเดินใน Cursive")
        for code in SiriWords.calls.keys {
            let all = [SiriWords.first(code)] + SiriWords.lines(code, units: .kilometres).map(\.words)
            XCTAssertEqual(Set(all).count, 6, code); XCTAssertTrue(all.allSatisfy { $0.contains("Cursive") && !$0.contains("$") && !$0.contains("%") }, "\(code): \(all)"); XCTAssertTrue(all[0].contains("Siri"), code)
        }
    }
    /// Siri hears the phone's language, not the app's, and does not speak every language of the app.
    func testTheLanguageSiriHears() {
        XCTAssertTrue(Set(SiriWords.calls.keys).isSubset(of: Tongue.all))
        for (phone, code) in [(["en-US"], "en"), (["de-CH", "en-US"], "de"), (["es-MX"], "es-419"), (["zh-Hant-HK"], "zh-HK"), (["nb-NO"], "nb"), (["pt-PT"], "pt-PT"), (["fr-CH"], "fr")] { XCTAssertEqual(SiriWords.code(phone), code) }
        XCTAssertEqual(SiriWords.code(["pl-PL"]), "en", "Siri speaks no Polish"); XCTAssertEqual(SiriWords.code(["pl-PL", "de-DE"]), "de"); XCTAssertEqual(SiriWords.code([]), "en")
    }
}
