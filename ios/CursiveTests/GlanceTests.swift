import CoreText
import XCTest
@testable import Cursive

/// What the widgets know and when they say it, from a made-up note. The clocks are fixed, so the machine's own zone changes
/// nothing.
final class GlanceTests: XCTestCase {
    private let pacific = TimeZone(identifier: "America/Los_Angeles")!
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = pacific; c.firstWeekday = 1; return c }
    /// A day of January 2027 in California. The 1st is a Friday.
    private func at(_ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date { calendar.date(from: DateComponents(year: 2027, month: 1, day: day, hour: hour, minute: minute))! }
    private func morning(_ day: Int, _ place: String = "Mount Tamalpais", sky: Glances.Sky = .fog) -> Glances.Morning {
        Glances.Morning(id: "osm:node/\(day)", place: place, light: at(day, 7, 20), zone: pacific.identifier, sky: sky)
    }
    private func plan(_ day: Int, leave: Date? = nil, name: String = "Sunrise") -> Glances.Plan { Glances.Plan(id: UUID(), place: "Point Reyes", light: at(day, 7, 20), zone: pacific.identifier, name: name, leave: leave) }
    private func note(_ best: [Glances.Morning] = [], plans: [Glances.Plan] = [], days: Glances.Days = .init(), at written: Date? = nil, member: Bool = true) -> Glances.Snapshot {
        var n = Glances.Snapshot(written: written ?? at(5), member: member, language: "en")
        n.mornings = Glances.Mornings(at: written ?? at(5), best: best, each: best.map { Glances.Ahead(day: Glances.Day($0.light, pacific), light: $0.light, sky: $0.sky) })
        n.plans = plans; n.days = days
        return n
    }
    private func out(_ day: Int, _ minutes: Double, hour: Int = 9) -> Effort { Effort(id: UUID(), start: at(day, hour), end: at(day, hour) + minutes * 60, moving: minutes * 60) }

    // MARK: The note

    func testWhatIsWrittenIsRead() throws {
        var n = note([morning(7)], plans: [plan(8, leave: at(8, 5, 48))], days: Glances.days([out(4, 40), out(5, 90)], goal: 4, now: at(5), calendar: calendar))
        n.mornings?.best[0].photo = .init(from: URL(string: "https://upload.wikimedia.org/a/960px-a.jpg")!, file: "db-1-960.jpg", top: 0.2, foot: 0.6)
        n.plans[0].others = 2; n.look = "dusk"; n.miles = false; n.fahrenheit = false; n.language = "de"
        XCTAssertEqual(Glances.Box.decode(try XCTUnwrap(Glances.Box.encode(n))), n)
        // One of another version is left alone, whatever else it holds.
        XCTAssertNil(Glances.Box.decode(Data(#"{"form":2}"#.utf8))); XCTAssertNil(Glances.Box.decode(Data("{}".utf8))); XCTAssertNil(Glances.Box.decode(Data()))
        var other = n; other.form = 2
        XCTAssertNil(Glances.Box.decode(try XCTUnwrap(Glances.Box.encode(other))))
    }
    /// In the app's own group and under a name of its own: the real one is never touched.
    func testTheKeychainKeepsIt() throws {
        let box = Glances.Box(service: "app.cursive.glance.tests", account: UUID().uuidString, shared: false), n = note([morning(7)])
        defer { box.clear() }
        XCTAssertNil(box.read())
        guard box.write(n) else { throw XCTSkip("No Keychain here") }
        XCTAssertEqual(box.read(), n)
        var later = n; later.member = false
        XCTAssertTrue(box.write(later)); XCTAssertEqual(box.read(), later)
        box.clear(); XCTAssertNil(box.read())
    }
    /// The team's letters before the name differ from build to build. Any other group than the app's own is left alone.
    func testTheSharedGroupIsFoundBesideTheOwnOne() {
        XCTAssertEqual(Glances.Box.group(own: "JQ2ZR3LW8T.app.cursive", app: "app.cursive"), "JQ2ZR3LW8T.app.cursive.shared")
        XCTAssertEqual(Glances.Box.group(own: "app.cursive.prototype", app: "app.cursive.prototype"), "app.cursive.shared")
        XCTAssertNil(Glances.Box.group(own: "JQ2ZR3LW8T.app.cursive.shared", app: "app.cursive"))
        XCTAssertNil(Glances.Box.group(own: "JQ2ZR3LW8T.app.cursive.shared", app: "com.mariolindev.cursive"))
    }
    /// New items without a group land in the first one listed: the keys to the account stay the app's alone.
    func testTheAccountStaysInTheAppsOwnGroup() throws {
        let ios = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        func groups(_ file: String) throws -> [String]? {
            let all = try PropertyListSerialization.propertyList(from: Data(contentsOf: ios.appending(path: file)), format: nil) as? [String: Any]
            return all?["keychain-access-groups"] as? [String]
        }
        let own = "$(AppIdentifierPrefix)$(CFBundleIdentifier)", shared = "$(AppIdentifierPrefix)app.cursive.shared"
        for file in ["Cursive.entitlements", "CursiveRelease.entitlements"] { XCTAssertEqual(try groups(file), [own, shared], file) }
        XCTAssertEqual(try groups("CursiveWidgets.entitlements"), [shared])
    }

    /// What stays in the app: where somebody is, who comes along, and what came out of Health.
    func testNothingOfTheseIsWrittenDown() throws {
        let here = 1234.5
        let gem = Gem(candidate: Candidate(id: "Quiet Hill@37.92411,-122.59631", name: "Quiet Hill", kind: .peak, metres: here, latitude: 37.92411, longitude: -122.59631, ele: 784), area: "Marin County, California")
        let m = BestMornings.Morning(gem: gem, date: at(7, 7, 20), event: .sunrise, sight: .aboveClouds, score: 1, reason: "Clear above, fog below", relief: 700, rain: false)
        var p = Cursive.Plan(placeID: "osm:node/1", placeName: "Quiet Hill", kind: .peak, lat: 37.92411, lon: -122.59631, moment: at(8, 7, 20), momentName: "Sunrise")
        p.crew = [Person(id: "1", name: "Maya Lindholm")]; p.people = 2; p.drive = [[37.33211, -121.89121]]; p.meet = "Maya's house"
        var n = Glances.Snapshot(written: at(5), member: true, language: "en")
        n.mornings = Glances.mornings(.init(list: [m], all: [m], each: [m], poor: false, days: 3), at: at(5)); n.plans = [Glances.plan(p, others: 1)]
        let said = try XCTUnwrap(String(data: XCTUnwrap(Glances.Box.encode(n)), encoding: .utf8))
        for secret in ["37.9", "122.5", "37.3", "121.8", "1234", "Maya", "house", "lat", "lon"] { XCTAssertFalse(said.contains(secret), "\(secret) in \(said)") }
        XCTAssertTrue(said.contains("Quiet Hill")); XCTAssertEqual(n.mornings?.best.first?.id, ""); XCTAssertEqual(n.mornings?.best.first?.area, "Marin County")
        XCTAssertEqual(n.plans.first?.others, 1)
        XCTAssertFalse(Glances.withHealth)
    }
    /// "Rain" only where it is in the forecast; a forecast without a good morning has no best one.
    func testTheSkyOfAMorning() {
        func m(_ sight: BestMornings.Sight, rain: Bool? = nil) -> BestMornings.Morning {
            .init(gem: Gem(candidate: Candidate(id: "a", name: "Mount Diablo", kind: .peak, metres: 0, latitude: 37.88, longitude: -121.91)), date: at(7, 7, 20), event: .sunrise, sight: sight, score: 1, reason: "", rain: rain)
        }
        XCTAssertEqual([m(.aboveClouds), m(.colour), m(.clear), m(.none), m(.none, rain: true), m(.none, rain: false)].map(Glances.sky), [.fog, .colour, .clear, .cloud, .rain, .cloud])
        let poor = Glances.mornings(.init(list: [m(.none)], each: [m(.none)], poor: true, days: 3), at: at(5))
        XCTAssertEqual(poor.best, []); XCTAssertEqual(poor.each.count, 1)
        XCTAssertEqual(Glances.mornings(.init(list: [m(.clear)], poor: false, days: 3), at: at(5)).best.first?.short, "Mt. Diablo")
    }
    func testNamesSaidShorter() {
        XCTAssertEqual(Glances.short("Mount Tamalpais"), "Mt. Tamalpais"); XCTAssertNil(Glances.short("Point Reyes")); XCTAssertNil(Glances.short("Mountain Lake"))
    }

    // MARK: Best morning

    /// The one that has passed goes, and the next best one stands there: nothing has to run for it.
    func testAMorningThatHasPassedLeaves() {
        let n = note([morning(7), morning(6, "Mount Diablo", sky: .clear)])
        func place(_ t: Date) -> String? { if case .one(let m, _, _) = Glances.morning(n, at: t) { m.place } else { nil } }
        XCTAssertEqual(place(at(5)), "Mount Tamalpais"); XCTAssertEqual(place(at(7, 7, 49)), "Mount Tamalpais")
        // The better one is over; the lesser was before it.
        XCTAssertNil(place(at(7, 7, 50))); XCTAssertEqual(Glances.morning(n, at: at(7, 7, 50)), .blank(.again))
        let turned = note([morning(6), morning(7, "Mount Diablo")])
        if case .one(let m, let now, _) = Glances.morning(turned, at: at(6, 7, 20)) { XCTAssertEqual(m.place, "Mount Tamalpais"); XCTAssertTrue(now) } else { XCTFail("Its light is there") }
        if case .one(let m, let now, _) = Glances.morning(turned, at: at(6, 7, 50)) { XCTAssertEqual(m.place, "Mount Diablo"); XCTAssertFalse(now) } else { XCTFail("The next one") }
    }
    /// The moments iOS is given: the light, its end, and then the next morning. None before now, none that changes nothing.
    func testTheMomentsOfTheMornings() {
        let n = note([morning(6), morning(7, "Mount Diablo")]), from = at(5, 20), all = Glances.mornings(n, from: from)
        XCTAssertEqual(all.first, from); XCTAssertEqual(all, all.sorted()); XCTAssertEqual(Set(all).count, all.count)
        for t in [at(6, 7, 20), at(6, 7, 50), at(7, 7, 20), at(7, 7, 50)] { XCTAssertTrue(all.contains(t), "\(t)") }
        for (a, b) in zip(all, all.dropFirst()) { XCTAssertNotEqual(Glances.morning(n, at: a), Glances.morning(n, at: b)) }
        XCTAssertEqual(Glances.mornings(nil, from: from), [from]); XCTAssertEqual(Glances.mornings(note(member: false), from: from), [from])
    }
    /// Old news is no news: after three days without a new look the forecast is not shown.
    func testAForecastGetsOld() {
        let n = note([morning(12)])
        if case .one = Glances.morning(n, at: at(8, 11)) {} else { XCTFail("Still worth showing") }
        XCTAssertEqual(Glances.morning(n, at: at(8, 12)), .blank(.again))
        XCTAssertEqual(Glances.mornings(n, from: at(5)).last, at(8, 12))
    }
    /// Ten days in a row from the next one still to come, with a dash where nothing is known.
    func testTheDaysAhead() {
        let n = note([morning(7), morning(5), morning(9)])
        func days(_ t: Date) -> [Glances.Look] { if case .one(_, _, let ahead) = Glances.morning(n, at: t) { ahead } else { [] } }
        XCTAssertEqual(days(at(5, 6)).first?.day.number, 20_270_105); XCTAssertEqual(days(at(5, 9)).first?.day.number, 20_270_106)
        XCTAssertEqual(days(at(5, 9)).count, 10); XCTAssertEqual(days(at(5, 9)).map(\.sky), [nil, .fog, nil, .fog] + Array(repeating: nil, count: 6))
        XCTAssertTrue(days(at(5, 9)).contains { $0.day.number == 20_270_107 })
    }

    // MARK: Without facts

    /// Not paid for: every widget asks to open Cursive, whatever the note holds. Nothing known: the same, in other words.
    func testWithoutFacts() {
        let closed = note([morning(7)], plans: [plan(8)], days: Glances.days([out(5, 60)], goal: 3, now: at(5), calendar: calendar), member: false)
        XCTAssertEqual(Glances.morning(closed, at: at(5)), .blank(.closed)); XCTAssertEqual(Glances.plan(closed, at: at(5)), .blank(.closed)); XCTAssertEqual(Glances.week(closed, at: at(5), zone: pacific), .blank(.closed))
        XCTAssertEqual(Glances.morning(nil, at: at(5)), .blank(.first)); XCTAssertEqual(Glances.plan(nil, at: at(5)), .blank(.first)); XCTAssertEqual(Glances.week(nil, at: at(5), zone: pacific), .blank(.first))
        var unseen = note(); unseen.mornings = nil
        XCTAssertEqual(Glances.morning(unseen, at: at(5)), .blank(.first)); XCTAssertEqual(Glances.plan(unseen, at: at(5)), .blank(.none))
        XCTAssertEqual(Glances.morning(note(), at: at(5)), .blank(.again))
    }

    // MARK: Next plan

    func testAPlanFromLeavingToItsLight() {
        let n = note(plans: [plan(9), plan(8, leave: at(8, 5, 48))])
        func phase(_ t: Date) -> Glances.PlanFace.Phase? { if case .one(_, let p) = Glances.plan(n, at: t) { p } else { nil } }
        XCTAssertEqual([at(8, 5, 47), at(8, 5, 48), at(8, 7, 19), at(8, 7, 20), at(8, 7, 50)].map(phase), [.ahead, .leave, .leave, .light, .ahead])
        XCTAssertEqual(Glances.plan(n, at: at(9, 7, 50)), .blank(.none))
        // At midnight the word for its day changes, though the plan does not.
        let all = Glances.plans(n, from: at(7, 20))
        for t in [at(8, 5, 48), at(8, 7, 20), at(8, 7, 50), at(9, 7, 20), at(9, 7, 50)] { XCTAssertTrue(all.contains(t), "\(t)") }
        XCTAssertEqual(all, all.sorted()); XCTAssertLessThanOrEqual(all.count, 8)
    }
    /// Nobody knows the drive: then no time to leave is said, only when the light is.
    func testWithoutADriveNoTimeToLeave() {
        var p = Cursive.Plan(placeID: "a", placeName: "Point Reyes", kind: .view, lat: 38, lon: -123, moment: at(8, 7, 20), momentName: "Sunrise")
        p.driveMinutes = 50
        XCTAssertNil(Glances.plan(p, others: 0).leave); XCTAssertNil(Glances.plan(p, others: 0).drive)
        p.steps = [.init(time: at(8, 5, 48), title: "Leave", detail: "")]
        XCTAssertEqual(Glances.plan(p, others: 0).leave, at(8, 5, 48)); XCTAssertEqual(Glances.plan(p, others: 0).drive, 50)
        XCTAssertTrue(plan(8).lit); XCTAssertFalse(plan(8, name: "Afternoon").lit)
    }

    // MARK: The days

    /// Five steps, by the time spent moving, in one place.
    func testTheFiveSteps() {
        XCTAssertEqual([0, 1, 14.9, 15, 29.9, 30, 44, 45, 74, 75, 400].map { Glances.step($0 * 60) }, [0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5])
        XCTAssertEqual(Set((0...200).map { Glances.step(Double($0) * 60) }), Set(0...5))
    }
    func testTheLogKeepsADayItsStep() throws {
        // The 3rd has two outings that make one hour; a slip of the finger is no outing.
        let days = Glances.days([out(5, 10), out(3, 30), out(3, 30, hour: 17), out(2, 0.5), out(1, 20)], goal: 4, now: at(5), calendar: calendar)
        XCTAssertEqual((1...7).map { days.step(Glances.Day(20_270_100 + $0)) }, [2, 0, 4, 0, 1, 0, 0])
        XCTAssertEqual(days.goal, 4); XCTAssertEqual(days.last, Glances.Day(20_270_105)); XCTAssertEqual(days.step(Glances.Day(20_200_101)), 0)
        guard case .one(let w) = Glances.week(note(days: days), at: at(5, 20), zone: pacific, first: 1) else { return XCTFail("There is a week") }
        XCTAssertEqual(w.week.map(\.day.number), Array(20_270_103...20_270_109)); XCTAssertEqual(w.week.map(\.step), [4, 0, 1, 0, 0, 0, 0])
        XCTAssertEqual(w.week.map(\.today), [false, false, true, false, false, false, false]); XCTAssertEqual(w.week.map(\.ahead), [false, false, false, true, true, true, true])
        XCTAssertEqual(w.out, 2); XCTAssertFalse(w.met); XCTAssertTrue(w.today)
        XCTAssertEqual(w.log.count, 26); XCTAssertTrue(w.log.allSatisfy { $0.count == 7 }); XCTAssertEqual(w.log.last, w.week)
        XCTAssertEqual(w.log[24].map(\.step), [0, 0, 0, 0, 0, 2, 0])
    }
    /// The days in a row are the app's own, and end by themselves at the midnight after the last day that could have kept them.
    func testTheDaysInARowEndByThemselves() throws {
        let all = [out(3, 30), out(4, 30), out(5, 30)], days = Glances.days(all, goal: nil, now: at(5, 20), calendar: calendar), streak = Streak(all, now: at(5, 20), calendar: calendar)
        XCTAssertEqual(days.row, streak.days); let until = try XCTUnwrap(streak.until), last = Glances.Day(until, pacific)
        XCTAssertEqual(days.until, last); XCTAssertEqual(days.row(on: last), streak.days); XCTAssertEqual(days.row(on: last.moved(1)), 0)
        func row(_ t: Date) -> Int? { if case .one(let w) = Glances.week(note(days: days), at: t, zone: pacific) { w.row } else { nil } }
        XCTAssertEqual(row(until + 3_600), streak.days); XCTAssertEqual(row(last.moved(1).date(pacific)), 0)
        XCTAssertEqual(Glances.days([], goal: nil, now: at(5), calendar: calendar).row, 0)
    }
    /// Every midnight for a week: the ring moves on to the new day.
    func testTheMidnights() {
        let all = Glances.weeks(note(), from: at(5, 20), zone: pacific)
        XCTAssertEqual(all, [at(5, 20)] + (6...12).map { at($0, 0) }); XCTAssertEqual(Glances.weeks(nil, from: at(5), zone: pacific), [at(5)])
    }
    /// A date without a clock, across the end of a year and the night the clocks change.
    func testDays() {
        let new = Glances.Day(20_261_231)
        XCTAssertEqual(new.moved(1).number, 20_270_101); XCTAssertEqual(new.moved(-31).number, 20_261_130); XCTAssertEqual(new.days(to: Glances.Day(20_270_301)), 60)
        XCTAssertEqual(new.weekday, 5); XCTAssertEqual(new.week(from: 1).number, 20_261_227); XCTAssertEqual(new.week(from: 2).number, 20_261_228); XCTAssertEqual(new.week(from: 5), new)
        let change = Glances.Day(20_270_314)
        XCTAssertEqual(change.moved(1).date(pacific).timeIntervalSince(change.date(pacific)), 23 * 3_600)
        XCTAssertEqual(Glances.Day(at(5, 23, 59), pacific).number, 20_270_105); XCTAssertEqual(Glances.Day(at(5, 23, 59), .gmt).number, 20_270_106)
    }

    // MARK: Words

    @MainActor func testATimeAsAFaceSetsIt() {
        let was = Tongue.code; defer { Tongue.use(was) }
        Tongue.use("en")
        let t = Glances.time(at(7, 6, 42), pacific)
        XCTAssertEqual(t.digits.filter(\.isNumber), "642"); XCTAssertFalse(t.digits.contains("M"))
        if let half = t.half { XCTAssertEqual(half, "AM"); XCTAssertFalse(t.first); XCTAssertEqual(t.said, "6:42 AM") } else { XCTAssertEqual(t.said, t.digits) }
    }
    /// The number stands large on its own, and the rest of its sentence beside it.
    @MainActor func testTheWordsBesideANumber() {
        let was = Tongue.code; defer { Tongue.use(was) }
        Tongue.use("en")
        XCTAssertEqual(Glances.beside(12, "12 days in a row"), "days in a row"); XCTAssertEqual(Glances.beside(1, "1 day"), "day"); XCTAssertEqual(Glances.beside(0, "0 days"), "days")
        // Languages that put one and two into the word itself.
        XCTAssertEqual(Glances.beside(1, "يوم واحد"), "يوم"); XCTAssertEqual(Glances.beside(2, "يومان على التوالي"), "على التوالي"); XCTAssertEqual(Glances.beside(2, "يومان"), "يومان")
    }
    /// Days in columns are named one way, as long as the columns allow.
    @MainActor func testTheNamesOfDaysInColumns() {
        let was = Tongue.code; defer { Tongue.use(was) }
        let days = (3...9).map { Glances.Day(at($0), pacific) }
        Tongue.use("en")
        XCTAssertEqual(Glances.names(days, .narrow), ["S", "M", "T", "W", "T", "F", "S"]); XCTAssertEqual(Glances.names(days, .short), ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]); XCTAssertEqual(Glances.names(days, .abbreviated), ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"])
        // Two signs are too wide for ten columns, and no name ends with a dot.
        Tongue.use("zh-Hans"); XCTAssertEqual(Glances.names(days, .short), ["日", "一", "二", "三", "四", "五", "六"]); XCTAssertEqual(Glances.names(days, .abbreviated).first, "周日")
        for code in Tongue.all { Tongue.use(code); for symbol in [Date.FormatStyle.Symbol.Weekday.narrow, .short, .abbreviated] { XCTAssertFalse(Glances.names(days, symbol).contains { $0.isEmpty || $0.hasSuffix(".") }, code) } }
    }
    /// Words in letters that Manrope and Inter do not have are set in the system's face, and only these: `Glances.ours` names the
    /// languages, the two files and the words of the app decide.
    @MainActor func testTheFacesHaveTheLetters() throws {
        let was = Tongue.code; defer { Tongue.use(was) }
        let resources = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Cursive/Resources")
        guard FileManager.default.fileExists(atPath: resources.path) else { throw XCTSkip("The project is not on this machine.") }
        let faces = try ["Manrope", "Inter"].map { name in
            let all = CTFontManagerCreateFontDescriptorsFromURL(resources.appending(path: "Fonts/\(name).ttf") as CFURL) as? [CTFontDescriptor]
            return CTFontCopyCharacterSet(CTFontCreateWithFontDescriptor(try XCTUnwrap(all?.first), 12, nil)) as CharacterSet
        }
        XCTAssertGreaterThan(Tongue.all.count, 50)
        for code in Tongue.all {
            let words = try XCTUnwrap(NSDictionary(contentsOf: resources.appending(path: "Languages/\(code).lproj/Localizable.strings")) as? [String: String], code)
            let letters = Set(words.values.joined().unicodeScalars.filter(CharacterSet.letters.contains))
            Tongue.use(code); XCTAssertEqual(Glances.ours, letters.allSatisfy { l in faces.allSatisfy { $0.contains(l) } }, code)
        }
    }
    func testADayIsSaidByItsNameWithinAWeek() {
        XCTAssertEqual([at(5, 8), at(5, 23), at(6, 1), at(11, 7), at(12, 7), at(4, 7)].map { Glances.distance($0, from: at(5, 7), pacific) }, [.today, .today, .week, .week, .far, .today])
    }
    /// Every widget has a name and says what it is about, in few words.
    @MainActor func testTheirNames() {
        for kind in Glances.Kind.allCases {
            XCTAssertFalse(kind.name.isEmpty); XCTAssertLessThan(kind.about.count, 60)
            for why in [Glances.Blank.closed, .first, .none, .again] { for small in [true, false] { let b = Glances.blank(kind, why, small: small); XCTAssertFalse(b.title.isEmpty); XCTAssertFalse(b.line.isEmpty) } }
        }
    }

    // MARK: Links

    func testALinkIsReadAsItWasWritten() throws {
        let id = UUID(), light = at(7, 7, 20)
        for link in [Glances.Link.home, .mornings, .places, .week, .goal, .log, .morning("osm:way/123", light), .plan(id), .people(id), .start(nil), .start("ride")] {
            XCTAssertEqual(link.url.scheme, "cursive"); XCTAssertEqual(Glances.Link(link.url), link, link.url.absoluteString)
        }
        XCTAssertEqual(Glances.Link.start("run").url.absoluteString, "cursive://start?sport=run"); XCTAssertEqual(Glances.Link.week.url.absoluteString, "cursive://week")
        // An invitation is not ours, and what makes no sense opens nothing.
        for other in ["cursive://join/ABCDEF123456", "https://cursive.run/week", "cursive://plan", "cursive://plan?id=1", "cursive://"] { XCTAssertNil(Glances.Link(try XCTUnwrap(URL(string: other))), other) }
        XCTAssertEqual(Glances.Link(try XCTUnwrap(URL(string: "cursive://morning?place=x&at=nan"))), .mornings)
    }
    /// A tap goes to what the face shows at that moment, and where it shows nothing to what it asks for.
    func testWhereATapLeads() {
        let next = plan(7, leave: at(7, 6)), n = note([morning(7)], plans: [next]), empty = note()
        XCTAssertEqual(Glances.Kind.allCases.map { Glances.link($0, n, at: at(5)) }, [.morning("osm:node/7", at(7, 7, 20)), .week, .plan(next.id), .log, .start("run")])
        XCTAssertEqual(Glances.Kind.allCases.map { Glances.link($0, empty, at: at(5)) }, [.mornings, .week, .places, .log, .start("run")])
        // Nobody has paid yet: whatever is tapped, the app opens where that is offered.
        XCTAssertEqual(Glances.Kind.allCases.map { Glances.link($0, note([morning(7)], plans: [next], member: false), at: at(5)) }, Array(repeating: .home, count: 5))
        XCTAssertEqual(Glances.link(.start, n, at: at(5), sport: "ride"), .start("ride")); XCTAssertEqual(Glances.link(.morning, nil, at: at(5)), .home)
    }
    /// A tap opens once, and a workout goes the way it goes from Siri.
    @MainActor func testATapOpensOnce() {
        let links = Links(); defer { Asked.shared.workout = nil }
        links.open(.week); XCTAssertEqual(links.asked, .week); XCTAssertEqual(links.take(), .week); XCTAssertNil(links.take())
        links.open(.start("hike")); XCTAssertNil(links.asked); XCTAssertEqual(Asked.shared.workout?.kind, .hike)
        links.open(.start("swim")); XCTAssertEqual(links.take(), .start("swim"))
    }
    /// The morning that was tapped is found again in the last answer, also when a newer one moved it by a minute.
    @MainActor func testAMorningIsFoundAgain() throws {
        let gem = Gem(candidate: Candidate(id: "osm:node/7", name: "Mount Tamalpais", kind: .peak, metres: 0, latitude: 37.92, longitude: -122.59))
        let m = BestMornings.Morning(gem: gem, date: at(7, 7, 21), event: .sunrise, sight: .clear, score: 1, reason: "")
        let state = Mornings.State.found(.init(list: [m], poor: false, days: 3), .init(location: .init(latitude: 37, longitude: -122), town: nil, zone: pacific), now: at(5))
        XCTAssertEqual(LinkedPage.opening(.morning("osm:node/7", at(7, 7, 20)), in: state)?.gem.id, "osm:node/7")
        XCTAssertNil(LinkedPage.opening(.morning("osm:node/8", at(7, 7, 20)), in: state)); XCTAssertNil(LinkedPage.opening(.morning("osm:node/7", at(8, 7, 20)), in: state)); XCTAssertNil(LinkedPage.opening(.week, in: state))
    }
}
