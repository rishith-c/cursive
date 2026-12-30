import StoreKit
import StoreKitTest
import XCTest
@testable import Cursive

/// What the membership page is told: which plan, what happens next and when. A cancelled membership counts until its last
/// day, one whose card was refused while its grace period lasts, and nothing anywhere calls the app Pro.
final class MembershipTests: XCTestCase {
    private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    private func day(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12) -> Date { utc.date(from: DateComponents(year: y, month: m, day: d, hour: hour))! }
    private func said(_ m: Membership, _ calendar: Calendar? = nil) -> [String] {
        let lines = m.lines(calendar: calendar ?? utc, locale: Locale(identifier: "en_US"))
        return [lines.title, lines.detail]
    }
    private var yearly: Membership { Membership(plan: .yearly, until: day(2027, 12, 28), renews: true, price: "$49.99", failing: false, since: day(2026, 12, 28)) }

    // MARK: The words

    func testOneThatRenews() {
        var m = yearly
        XCTAssertEqual(said(m), ["Yearly", "Renews December 28, 2027 for $49.99."])
        m.plan = .monthly; m.until = day(2027, 1, 28); m.price = "$9.99"
        XCTAssertEqual(said(m), ["Monthly", "Renews January 28, 2027 for $9.99."])
        m.price = nil
        XCTAssertEqual(said(m), ["Monthly", "Renews January 28, 2027."], "a price that is not known is not named")
        m.until = nil
        XCTAssertEqual(said(m), ["Monthly", "Renews by itself until you cancel."])
    }

    func testOneThatWasCancelled() {
        var m = yearly; m.renews = false; m.price = nil
        XCTAssertEqual(said(m), ["Yearly", "Ends December 28, 2027. You keep Cursive until then."])
        // Cancelled after the card was refused: there is nothing left to pay.
        m.failing = true
        XCTAssertEqual(said(m), ["Yearly", "Ends December 28, 2027. You keep Cursive until then."])
        m.until = nil
        XCTAssertEqual(said(m), ["Yearly", "Canceled. It does not renew."])
    }

    func testOneWhosePaymentFailed() {
        var m = yearly; m.failing = true
        XCTAssertEqual(said(m), ["Yearly", "Your last payment did not go through. Update your card to keep Cursive."])
    }

    func testOneThatChangesToAnotherPlan() {
        var m = yearly; m.changesTo = .monthly; m.price = "$9.99"
        XCTAssertEqual(said(m), ["Yearly", "Changes to Monthly on December 28, 2027 for $9.99."])
        m.price = nil
        XCTAssertEqual(said(m), ["Yearly", "Changes to Monthly on December 28, 2027."])
    }

    /// Before the App Store has said how it goes on, only what is true either way: it may have been cancelled.
    func testOneTheAppStoreHasNotAnsweredFor() {
        var m = yearly; m.price = nil; m.known = false
        XCTAssertEqual(said(m), ["Yearly", "Paid until December 28, 2027."])
    }

    func testLifetime() {
        var m = Membership(plan: .lifetime, renews: false, failing: false, since: day(2026, 12, 28))
        XCTAssertEqual(said(m), ["Lifetime", "Yours for good. Nothing renews."])
        // A yearly or monthly one that was not stopped would be charged again for nothing.
        m.renews = true
        XCTAssertEqual(said(m), ["Lifetime", "Yours for good, but your subscription still renews. Cancel it to avoid another charge."])
        m.known = false
        XCTAssertEqual(said(m), ["Lifetime", "Yours for good. If your subscription still renews, cancel it."])
    }

    /// The day is the one where the person is, not in Greenwich.
    func testTheDayIsTheirOwn() {
        var m = yearly, there = utc; m.until = day(2027, 12, 29, hour: 3); there.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        XCTAssertEqual(said(m)[1], "Renews December 29, 2027 for $49.99."); XCTAssertEqual(said(m, there)[1], "Renews December 28, 2027 for $49.99.")
    }

    /// The next payment looks like the prices the App Store gives; in other money, or before those are read, it still says
    /// which money it is, and an amount without its money is not shown.
    func testTheNextPaymentIsPrintedAsThePrices() {
        let amount = Decimal(string: "39.99"), whole = Decimal(49), dollars = Decimal.FormatStyle.Currency(code: "USD", locale: Locale(identifier: "en_US"))
        XCTAssertEqual(Membership.printed(amount, "USD", like: dollars), "$39.99")
        XCTAssertEqual(Membership.printed(whole, "USD", like: dollars), "$49", "cents behind a whole amount"); XCTAssertEqual(Membership.printed(whole, "EUR", like: dollars), whole.money(.currency(code: "EUR")))
        XCTAssertEqual(Membership.printed(amount, "EUR", like: dollars), amount?.formatted(.currency(code: "EUR")))
        XCTAssertEqual(Membership.printed(amount, "USD", like: nil), amount?.formatted(.currency(code: "USD")))
        XCTAssertNil(Membership.printed(amount, nil, like: dollars)); XCTAssertNil(Membership.printed(nil, "USD", like: dollars))
    }

    // MARK: The pretended one of a test build

    /// Bought today, it renews a month or a year from now and on the same day after that; cancelled, it is there until its
    /// last day and then gone.
    @MainActor func testThePretendedOne() throws {
        let bought = day(2027, 1, 31)
        func made(_ plan: Offer.Plan, now: Date, ends: Date? = nil) -> Membership? { .pretended(plan, since: bought, ends: ends, now: now, calendar: utc) }
        let year = try XCTUnwrap(made(.yearly, now: bought)), month = try XCTUnwrap(made(.monthly, now: bought)), once = try XCTUnwrap(made(.lifetime, now: bought))
        XCTAssertEqual(said(year), ["Yearly", "Renews January 31, 2028 for $49.99."])
        XCTAssertEqual(said(month), ["Monthly", "Renews February 28, 2027 for $9.99."])
        XCTAssertEqual(said(once), ["Lifetime", "Yours for good. Nothing renews."])
        // Nothing here is the App Store's, so there is nothing for Apple's own pages to cancel or pay back.
        for m in [year, month, once] { XCTAssertEqual(m.since, bought); XCTAssertNil(m.transaction); XCTAssertNil(m.group); XCTAssertFalse(m.failing) }
        // On the day it is paid again, and a short month does not move the ones after it.
        XCTAssertEqual(made(.monthly, now: day(2027, 2, 28, hour: 11))?.until, day(2027, 2, 28)); XCTAssertEqual(made(.monthly, now: day(2027, 2, 28))?.until, day(2027, 3, 31))
        XCTAssertEqual(made(.yearly, now: day(2029, 6, 1))?.until, day(2030, 1, 31))
        let last = try XCTUnwrap(month.until), left = try XCTUnwrap(made(.monthly, now: day(2027, 2, 10), ends: last))
        XCTAssertFalse(left.renews); XCTAssertNil(left.price); XCTAssertEqual(said(left), ["Monthly", "Ends February 28, 2027. You keep Cursive until then."])
        XCTAssertNil(made(.monthly, now: last, ends: last), "it goes on after its last day")
        XCTAssertEqual(made(.lifetime, now: bought, ends: last), once, "Lifetime cannot be cancelled")
    }

    // MARK: The App Store's

    /// The test App Store takes a moment to tell of a change.
    @MainActor private func read(_ store: Store, until done: (Membership?) -> Bool) async throws {
        for _ in 0..<40 where !done(store.membership) { try await Task.sleep(for: .milliseconds(250)); await store.refresh() }
    }

    /// Cancelled, it is paid for until its last day and says when that is; taken back, it goes on.
    @MainActor func testACancelledOneCountsUntilItsLastDay() async throws {
        let session = try await EngineTests.shop()
        let store = Store(); await store.load()
        XCTAssertNil(store.membership)
        await store.buy(try XCTUnwrap(store.offers[.yearly]))
        let bought = try XCTUnwrap(store.membership), until = try XCTUnwrap(bought.until)
        XCTAssertEqual(bought.plan, .yearly); XCTAssertTrue(bought.renews); XCTAssertFalse(bought.failing); XCTAssertNil(bought.changesTo)
        XCTAssertEqual(until.timeIntervalSinceNow / 86_400, 365, accuracy: 2); XCTAssertNotNil(bought.group); XCTAssertNotNil(bought.transaction)
        if let price = bought.price { XCTAssertEqual(price, "$49.99") }
        let number = try XCTUnwrap(session.allTransactions().first).identifier
        try session.disableAutoRenewForTransaction(identifier: number)
        try await read(store) { $0?.renews == false }
        let left = try XCTUnwrap(store.membership)
        XCTAssertFalse(left.renews, "nothing says that it was cancelled"); XCTAssertNil(left.price)
        XCTAssertEqual(try XCTUnwrap(left.until).timeIntervalSince(until), 0, accuracy: 60, "cancelling moved its last day")
        XCTAssertTrue(store.pro, "out before the last day that is paid for"); XCTAssertEqual(store.plan, .yearly); XCTAssertTrue(PayGate.paid)
        try session.enableAutoRenewForTransaction(identifier: number)
        try await read(store) { $0?.renews == true }
        XCTAssertEqual(store.membership?.renews, true); XCTAssertTrue(store.pro)
    }

    /// A card that was refused: while the grace period lasts it counts, and says what to do.
    @MainActor func testOneInItsGracePeriodCounts() async throws {
        let session = try await EngineTests.shop(); defer { session.resetToDefaultState() }
        session.billingGracePeriodIsEnabled = true; session.shouldEnterBillingRetryOnRenewal = true
        let store = Store(); await store.load()
        await store.buy(try XCTUnwrap(store.offers[.monthly])); XCTAssertEqual(store.membership?.failing, false)
        try session.forceRenewalOfSubscription(productIdentifier: Store.monthly)
        try await read(store) { $0?.failing == true }
        XCTAssertEqual(store.membership?.failing, true, "nothing says that the card was refused")
        XCTAssertTrue(store.pro, "out on the day the card was refused"); XCTAssertEqual(store.plan, .monthly); XCTAssertTrue(PayGate.paid)
    }

    /// Lifetime beside a subscription that still renews: it says so and names the group to cancel, until that one is stopped.
    @MainActor func testLifetimeBesideOneThatRenews() async throws {
        let session = try await EngineTests.shop()
        let store = Store(); await store.load()
        await store.buy(try XCTUnwrap(store.offers[.monthly])); let group = store.membership?.group
        await store.buy(try XCTUnwrap(store.offers[.lifetime]))
        let both = try XCTUnwrap(store.membership)
        XCTAssertEqual(both.plan, .lifetime); XCTAssertNil(both.until); XCTAssertNil(both.price); XCTAssertTrue(both.renews); XCTAssertNotNil(group); XCTAssertEqual(both.group, group)
        try session.disableAutoRenewForTransaction(identifier: XCTUnwrap(session.allTransactions().first { $0.productIdentifier == Store.monthly }).identifier)
        try await read(store) { $0?.renews == false }
        XCTAssertEqual(store.membership?.renews, false); XCTAssertEqual(store.membership?.plan, .lifetime); XCTAssertTrue(store.pro)
    }

    /// Lifetime bought after a card was refused and nothing counted any more. The App Store goes on trying to be paid for the
    /// old one, so it says so all the same and names the group to cancel.
    @MainActor func testLifetimeBesideOneWhoseCardWasRefused() async throws {
        let session = try await EngineTests.shop(); defer { session.resetToDefaultState(); session.clearTransactions() }
        // A month takes ten seconds here: renewed by hand, the paid month would still run.
        session.timeRate = .oneRenewalEveryTenSeconds; session.billingGracePeriodIsEnabled = false; session.shouldEnterBillingRetryOnRenewal = true
        let store = Store(); await store.load()
        await store.buy(try XCTUnwrap(store.offers[.monthly])); let group = store.membership?.group
        for _ in 0..<100 where store.pro { try await Task.sleep(for: .milliseconds(250)); await store.refresh() }
        XCTAssertFalse(store.pro, "with no grace period a refused card still counts")
        await store.buy(try XCTUnwrap(store.offers[.lifetime]))
        XCTAssertEqual(store.plan, .lifetime)
        // Its last day has only just passed: the App Store may take a moment to say that it goes on trying.
        try await read(store) { $0?.renews == true }
        XCTAssertTrue(store.payingTwice, "nobody is told that the old one is charged for once the card works")
        XCTAssertEqual(store.membership?.renews, true); XCTAssertNotNil(group); XCTAssertEqual(store.membership?.group, group)
    }

    /// The purchases are read again and again, and the readings overlap: one that began before somebody paid and ends after
    /// it must not put them back before the prices.
    @MainActor func testAnOlderReadingDoesNotUndoAPurchase() async throws {
        let session = try await EngineTests.shop(); defer { session.resetToDefaultState(); session.clearTransactions(); PayGate.paid = false }
        let store = Store(); await store.load(); let offer = try XCTUnwrap(store.offers[.lifetime])
        for round in 1...8 {
            session.clearTransactions(); PayGate.paid = false
            for _ in 0..<40 where store.pro { try await Task.sleep(for: .milliseconds(50)); await store.refresh() }
            XCTAssertFalse(store.pro)
            var older: [Task<Void, Never>] = [], bought = false
            // Somebody who had paid once is looked up more closely, and that takes longer.
            let looks = Task { @MainActor in while !bought { PayGate.paid = true; older.append(Task { await store.refresh() }); try? await Task.sleep(for: .milliseconds(1)) } }
            await store.buy(offer); bought = true; await looks.value
            for look in older { await look.value }
            XCTAssertEqual(store.plan, .lifetime, "round \(round): paid for, and before the prices again"); XCTAssertTrue(store.pro); XCTAssertNotNil(store.membership)
        }
    }

    /// The App Store's list can lag behind a purchase. A year bought over a month counts at once all the same; a month bought
    /// over a year would only start when that ends, so it does not take the year's place.
    @MainActor func testAYearOverAMonthCountsBeforeTheListHasIt() async throws {
        let session = try await EngineTests.shop(); defer { session.resetToDefaultState(); session.clearTransactions(); PayGate.paid = false }
        let store = Store(); await store.load()
        await store.buy(try XCTUnwrap(store.offers[.monthly])); let late = await Store.counted(member: true); XCTAssertEqual(late.active?.productID, Store.monthly)
        store.list = { _ in late }
        await store.buy(try XCTUnwrap(store.offers[.yearly]))
        XCTAssertEqual(store.plan, .yearly, "a year is paid for, and it says Monthly"); XCTAssertEqual(store.membership?.plan, .yearly); XCTAssertTrue(store.pro); XCTAssertFalse(store.payingTwice)
        store.list = { await Store.counted(member: $0) }
        for _ in 0..<40 where await Store.counted(member: true).active?.productID != Store.yearly { try await Task.sleep(for: .milliseconds(250)) }
        await store.refresh(); XCTAssertEqual(store.plan, .yearly); XCTAssertEqual(store.membership?.plan, .yearly)
    }

    /// Lifetime bought over a month while the App Store's list does not answer: what it said before still stands, so the
    /// person hears that the month goes on. One that was cancelled before is not brought up.
    @MainActor func testLifetimeOverAMonthWithNoAnswer() async throws {
        for stopped in [false, true] {
            let session = try await EngineTests.shop(); defer { session.resetToDefaultState(); session.clearTransactions(); PayGate.paid = false }
            let store = Store(); await store.load()
            for _ in 0..<40 where store.pro { try await Task.sleep(for: .milliseconds(250)); await store.refresh() }
            await store.buy(try XCTUnwrap(store.offers[.monthly])); let group = store.membership?.group
            if stopped {
                try session.disableAutoRenewForTransaction(identifier: XCTUnwrap(session.allTransactions().first).identifier)
                try await read(store) { $0?.renews == false }
            }
            store.list = { _ in nil }
            await store.buy(try XCTUnwrap(store.offers[.lifetime]))
            XCTAssertEqual(store.plan, .lifetime); XCTAssertNotNil(group); XCTAssertEqual(store.membership?.group, group)
            XCTAssertEqual(store.payingTwice, !stopped, stopped ? "told of one that was cancelled" : "nobody is told that the month still renews"); XCTAssertEqual(store.membership?.renews, !stopped)
        }
    }

    /// Somebody pays while the purchases are read again (a notice, the app back in front), and that newer reading answers
    /// first: when `buy` is done, it is known whether the old one still renews, for that is asked for right then.
    @MainActor func testBuyingWaitsForWhatTheNewerReadingFinds() async throws {
        let session = try await EngineTests.shop(); defer { session.resetToDefaultState(); session.clearTransactions(); PayGate.paid = false }
        let store = Store(); await store.load(); let latch = Latch(), offer = try XCTUnwrap(store.offers[.lifetime])
        await store.buy(try XCTUnwrap(store.offers[.monthly]))
        store.list = { member in let paid = await Store.counted(member: member); await latch.hold(); return paid }
        let paying = Task { await store.buy(offer) }
        // Long enough for its reading to stand there too, beside those that a notice began.
        try await Task.sleep(for: .milliseconds(700)); await latch.pass()
        let newer = Task { await store.refresh() }, began = Date.now
        while store.plan != .lifetime, Date.now.timeIntervalSince(began) < 10 { await Task.yield() }
        await latch.letGo(); await paying.value
        XCTAssertEqual(store.plan, .lifetime); XCTAssertTrue(store.payingTwice, "nobody is told they would pay twice"); XCTAssertEqual(store.membership?.plan, .lifetime)
        await newer.value
    }

    /// A page that is left, or work in the background whose time is up, cuts its reading off. The App Store's list ends early
    /// then, as if nothing had ever been bought, and nobody who has paid may be put out for that.
    @MainActor func testAReadingThatIsCutOffTakesNothingAway() async throws {
        let session = try await EngineTests.shop(); defer { session.resetToDefaultState(); session.clearTransactions(); PayGate.paid = false }
        let store = Store(); await store.load()
        await store.buy(try XCTUnwrap(store.offers[.lifetime])); XCTAssertEqual(store.plan, .lifetime)
        // Before it has begun, and a little later each time.
        for turns in 0..<4 {
            let left = Task { await store.refresh() }
            for _ in 0..<turns { await Task.yield() }
            left.cancel(); await left.value
            XCTAssertTrue(store.pro, "cut off after \(turns) turns: paid for, and out"); XCTAssertEqual(store.plan, .lifetime); XCTAssertTrue(PayGate.paid, "the next start would wait at the gate")
        }
    }

    /// Cancelled on the day it was bought, a month is paid for all the same: in until its last day, however often it is read
    /// and at the next start too.
    @MainActor func testACancelledMonthIsKeptWhenReadAgain() async throws {
        let session = try await EngineTests.shop(); defer { session.resetToDefaultState(); session.clearTransactions(); PayGate.paid = false }
        let store = Store(); await store.load()
        await store.buy(try XCTUnwrap(store.offers[.monthly]))
        try session.disableAutoRenewForTransaction(identifier: XCTUnwrap(session.allTransactions().first).identifier)
        try await read(store) { $0?.renews == false }
        for reading in 1...2 {
            await store.refresh()
            let left = try XCTUnwrap(store.membership)
            XCTAssertFalse(left.renews, "nothing says that it was cancelled"); XCTAssertGreaterThan(try XCTUnwrap(left.until), .now)
            XCTAssertTrue(store.pro, "reading \(reading): out with paid days left"); XCTAssertEqual(store.plan, .monthly); XCTAssertTrue(PayGate.paid)
        }
        let next = Store(); XCTAssertTrue(next.pro)
        await next.refresh()
        XCTAssertTrue(next.pro, "out at the next start with paid days left"); XCTAssertEqual(next.plan, .monthly); XCTAssertTrue(PayGate.paid)
    }

    /// The app opens with what was known last time, so that nobody who has paid is shown a price while the purchases are
    /// read. The first reading that answers puts it right, whichever way it was wrong.
    @MainActor func testAStartBeginsWithWhatWasKnown() async throws {
        let session = try await EngineTests.shop(); defer { session.resetToDefaultState(); session.clearTransactions(); PayGate.paid = false }
        PayGate.paid = true
        let store = Store()
        XCTAssertTrue(store.pro, "somebody who has paid is shown a price"); XCTAssertFalse(store.checked); XCTAssertNil(store.plan)
        // Given back meanwhile, or another Apple Account: nothing is on the list.
        await store.refresh()
        XCTAssertTrue(store.checked); XCTAssertFalse(store.pro, "in with nothing paid for"); XCTAssertNil(store.plan); XCTAssertFalse(PayGate.paid)
        // Bought on another iPhone: this one has not heard of it.
        await store.load(); await store.buy(try XCTUnwrap(store.offers[.lifetime])); PayGate.paid = false
        let other = Store(); XCTAssertFalse(other.pro, "in before anything was read")
        await other.refresh()
        XCTAssertTrue(other.pro, "paid for, and still before the prices"); XCTAssertEqual(other.plan, .lifetime); XCTAssertTrue(PayGate.paid)
    }

    /// The App Store does not say how it goes on, for one that was cancelled: not "Renews", and still a way to cancel it.
    @MainActor func testWithoutAnAnswerItDoesNotSayThatItRenews() async throws {
        let session = try await EngineTests.shop()
        let store = Store(); await store.load()
        await store.buy(try XCTUnwrap(store.offers[.yearly]))
        try session.disableAutoRenewForTransaction(identifier: XCTUnwrap(session.allTransactions().first).identifier)
        guard case .verified(let bought) = await Transaction.latest(for: Store.yearly) else { return XCTFail("nothing was bought") }
        let m = Membership(bought, plan: .yearly, status: nil, like: nil)
        XCTAssertFalse(m.known); XCTAssertTrue(m.renews, "no way to cancel it"); XCTAssertNotNil(m.until); XCTAssertEqual(m.until, bought.expirationDate)
        XCTAssertTrue(said(m)[1].hasPrefix("Paid until "), said(m)[1])
    }

    /// Holds whoever comes. After `pass` the ones who come go through, and those who stand there wait until they are let go.
    private actor Latch {
        private var shut = true, held: [CheckedContinuation<Void, Never>] = []
        func hold() async { if shut { await withCheckedContinuation { held.append($0) } } }
        func pass() { shut = false }
        func letGo() { held.forEach { $0.resume() }; held = [] }
    }

    // MARK: The name

    /// There is one app, Cursive, and people are members of it. Reads everything a person can read, the screens' source, the
    /// widgets', the legal texts, what iOS asks and the App Store's names, and fails on the word Pro. Comments are left out.
    func testNothingIsCalledPro() throws {
        let ios = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        // "iPhone 17 Pro" is a phone.
        let word = try NSRegularExpression(pattern: #"(?<!iPhone \d\d )\bPro\b"#)
        var files = ["Info.plist", "Widgets-Info.plist", "CursiveTests/Cursive.storekit"].map { ios.appending(path: $0) }
        for folder in ["Cursive", "CursiveWidgets"] {
            let inside = try XCTUnwrap(FileManager.default.enumerator(at: ios.appending(path: folder), includingPropertiesForKeys: nil))
            files += inside.compactMap { $0 as? URL }.filter { ["swift", "txt"].contains($0.pathExtension) }
        }
        var found: [String] = []
        for file in files {
            for (i, line) in try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n").enumerated() {
                let text = file.pathExtension == "swift" ? Self.uncommented(line) : line
                if word.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil { found.append("\(file.lastPathComponent):\(i + 1)") }
            }
        }
        XCTAssertGreaterThan(files.count, 60, "the source was not found")
        XCTAssertEqual(found, [], "calls the app Pro")
    }

    /// A line of Swift without its comment. Two slashes inside a string are an address, not a comment.
    private static func uncommented(_ line: String) -> String {
        var quoted = false, last: Character = " ", i = line.startIndex
        while i < line.endIndex {
            if line[i] == "\"", last != "\\" { quoted.toggle() }
            if !quoted, line[i...].hasPrefix("//") { return String(line[..<i]) }
            last = line[i]; i = line.index(after: i)
        }
        return line
    }
    func testCommentsAreLeftOut() {
        XCTAssertEqual(Self.uncommented(#"    /// Free or Pro."#), "    "); XCTAssertEqual(Self.uncommented(#"Text("Pro") // Pro"#), #"Text("Pro") "#)
        XCTAssertEqual(Self.uncommented(#"open("https://a.b/Pro")"#), #"open("https://a.b/Pro")"#)
    }

    /// Past its last known day with no signal, a subscription still counts for two weeks; one known to be over does not.
    func testNoSignalIsNotTheEnd() {
        let ends = Date(timeIntervalSinceReferenceDate: 820_000_000), day = 86_400.0
        XCTAssertTrue(Store.lasts(after: ends, renews: nil, now: ends + 3 * day)); XCTAssertTrue(Store.lasts(after: ends, renews: true, now: ends + 3 * day))
        XCTAssertFalse(Store.lasts(after: ends, renews: false, now: ends + 60), "cancelled, and still in"); XCTAssertFalse(Store.lasts(after: ends, renews: nil, now: ends + 15 * day))
    }
}
