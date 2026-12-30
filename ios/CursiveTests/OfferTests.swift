import XCTest
@testable import Cursive

/// What the prices say. A day's share and a saving are worked out from the App Store's own prices, and a saving is only
/// ever said while it is real: before the day the price rises, with the App Store's price below the one it rises to.
final class OfferTests: XCTestCase {
    private let dollars = Decimal.FormatStyle.Currency(code: "USD", locale: Locale(identifier: "en_US"))
    private let euros = Decimal.FormatStyle.Currency(code: "EUR", locale: Locale(identifier: "de_DE"))
    private func plans(_ monthly: String, _ yearly: String, _ lifetime: String?, _ format: Decimal.FormatStyle.Currency? = nil) -> [Offer] {
        [(Offer.Plan.monthly, monthly), (.yearly, yearly), (.lifetime, lifetime)].compactMap { plan, price in
            price.map { Offer(plan: plan, price: Decimal(string: $0)!, format: format ?? dollars) }
        }
    }
    private var launch: [Offer] { plans("9.99", "49.99", "80") }
    private var regular: [Offer] { plans("9.99", "49.99", "120") }
    private let sale = LaunchSale.live
    private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    private func day(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12) -> Date { utc.date(from: DateComponents(year: y, month: m, day: d, hour: hour))! }
    /// The App Store puts a space that does not break before "€".
    private func plain(_ s: String?) -> String? { s?.replacingOccurrences(of: "\u{a0}", with: " ") }

    /// Only Lifetime has a launch price.
    func testTheSavingIsTheRealOne() throws {
        let once = try XCTUnwrap(sale.saving(launch[.lifetime]!))
        XCTAssertEqual(once.percent, 33); XCTAssertEqual(once.regular, "$120")
        XCTAssertEqual(Array(sale.regular.keys), [.lifetime])
        XCTAssertNil(sale.saving(launch[.monthly]!), "the month is not on sale"); XCTAssertNil(sale.saving(launch[.yearly]!), "the year is not on sale")
        // Rounded down, never up: 33.9 % is not called 34.
        XCTAssertEqual(LaunchSale(rises: "2027-04-01", regular: [.lifetime: 100]).saving(Offer(plan: .lifetime, price: Decimal(string: "66.10")!, format: dollars))?.percent, 33)
    }

    func testTheSaleEndsOnItsDay() {
        XCTAssertEqual(sale.date(calendar: utc), day(2027, 4, 1, hour: 0))
        XCTAssertTrue(sale.on(launch, now: day(2027, 3, 31, hour: 23), calendar: utc))
        XCTAssertFalse(sale.on(launch, now: day(2027, 4, 1, hour: 0), calendar: utc), "still on sale on the day the price rises")
        XCTAssertFalse(sale.on(launch, now: day(2028, 1, 1), calendar: utc))
        XCTAssertFalse(LaunchSale(rises: "soon", regular: sale.regular).on(launch, now: day(2027, 1, 1), calendar: utc), "a sale with no end")
    }

    /// The same day on an iPhone set to another calendar, where 2027 is another year.
    func testTheSaleEndsOnThatDayInEveryCalendar() {
        for id in [Calendar.Identifier.japanese, .buddhist, .islamicUmmAlQura, .hebrew] {
            var c = Calendar(identifier: id); c.timeZone = utc.timeZone
            XCTAssertEqual(sale.date(calendar: c), day(2027, 4, 1, hour: 0), "\(id)")
            XCTAssertTrue(sale.on(launch, now: day(2027, 3, 31), calendar: c), "\(id)")
            XCTAssertFalse(sale.on(launch, now: day(2027, 4, 1), calendar: c), "\(id): on after the price rose")
        }
    }

    /// No saving is said that the App Store does not give: the price already risen, Lifetime not sold, or another currency.
    func testNoSaleThatIsNotThere() {
        let now = day(2027, 1, 1)
        XCTAssertFalse(sale.on(regular, now: now, calendar: utc)); XCTAssertNil(sale.saving(regular[.lifetime]!))
        XCTAssertFalse(sale.on(plans("9.99", "49.99", nil), now: now, calendar: utc))
        XCTAssertFalse(sale.on([], now: now, calendar: utc))
        XCTAssertFalse(sale.on(plans("9.99", "49.99", "80", euros), now: now, calendar: utc), "the later price in euros is not known")
        // The other two are not part of it, whatever they cost.
        XCTAssertTrue(sale.on(plans("12", "59", "80"), now: now, calendar: utc))
    }

    /// A day of it, rounded up: that many days of it never come to less than the price.
    func testADaysShareNeverSoundsCheaper() {
        XCTAssertNil(launch[.monthly]!.day)
        XCTAssertEqual(launch[.yearly]!.day, "14¢"); XCTAssertGreaterThanOrEqual(14 * 365, 4_999)
        XCTAssertEqual(launch[.lifetime]!.day, "5¢"); XCTAssertGreaterThanOrEqual(5 * 1_826, 8_000)
        XCTAssertEqual(regular[.lifetime]!.day, "7¢")
        XCTAssertEqual(plans("9.99", "49.99", "2000")[.lifetime]!.day, "$1.10")
        let there = plans("9.99", "49.99", "79.99", euros)
        XCTAssertEqual(plain(there[.yearly]!.day), "0,14 €"); XCTAssertEqual(plain(there[.lifetime]!.day), "0,05 €")
    }

    /// A whole amount has no cents behind it, any other has them; each as its own currency is written.
    func testPricesAreShownAsTheAppStoreWritesThem() {
        XCTAssertEqual(launch.map(\.shown), ["$9.99", "$49.99", "$80"])
        XCTAssertEqual(plans("9.00", "49.50", "80.00").map(\.shown), ["$9", "$49.50", "$80"])
        XCTAssertEqual(plans("9.99", "49", "79.99", euros).map { plain($0.shown) }, ["9,99 €", "49 €", "79,99 €"])
        let yen = Decimal.FormatStyle.Currency(code: "JPY", locale: Locale(identifier: "en_US"))
        XCTAssertEqual(plans("1500", "8000", "12800", yen).map(\.shown), ["¥1,500", "¥8,000", "¥12,800"])
        XCTAssertEqual(plans("1500", "8000", "12800", yen)[.lifetime]!.day, "¥8", "yen have no cents")
        // The large amount on the pass says the same.
        for o in launch + plans("9.99", "49", "79.99", euros) { XCTAssertEqual(String(o.display(50).characters), o.shown) }
    }

    func testWhatIsChargedIsSaid() throws {
        let year = try XCTUnwrap(launch[.yearly]), month = try XCTUnwrap(launch[.monthly]), once = try XCTUnwrap(launch[.lifetime])
        XCTAssertEqual(year.terms.first, "$49.99 today, then every year until you cancel."); XCTAssertEqual(year.action, "Get Cursive yearly")
        XCTAssertEqual(month.terms.first, "$9.99 today, then every month until you cancel."); XCTAssertEqual(month.action, "Get Cursive monthly")
        for renews in [year, month] { XCTAssertEqual(renews.terms.second, "Cancel at least a day before it renews.") }
        XCTAssertEqual(once.terms.first, "$80 today. No renewals."); XCTAssertNil(once.terms.second); XCTAssertEqual(once.action, "Get Cursive for life")
    }

    /// The test App Store's products, written as they are to be entered in App Store Connect.
    private struct File: Decodable {
        struct Words: Decodable { var displayName, description: String }
        struct Item: Decodable { var productID, displayPrice, referenceName: String; var localizations: [Words] }
        struct Group: Decodable { var name: String; var localizations: [Words]; var subscriptions: [Item] }
        var products: [Item], subscriptionGroups: [Group]
        var sold: [Item] { products + subscriptionGroups.flatMap(\.subscriptions) }
        static func read() throws -> File {
            try JSONDecoder().decode(File.self, from: Data(contentsOf: XCTUnwrap(Bundle(for: OfferTests.self).url(forResource: "Cursive", withExtension: "storekit"))))
        }
    }

    /// The test build's prices, the test App Store's and the ones to enter in App Store Connect are the same.
    @MainActor func testTheTestPricesAreThePlannedOnes() throws {
        // As numbers: the file writes "80.00".
        let sold = Dictionary(uniqueKeysWithValues: try File.read().sold.map { ($0.productID, Decimal(string: $0.displayPrice)) })
        XCTAssertEqual(sold, Dictionary(uniqueKeysWithValues: Store.planned.map { ($0.id, $0.price) }))
        XCTAssertEqual(Store.planned.map(\.price), ["9.99", "49.99", "80"].compactMap { Decimal(string: $0) })
        XCTAssertEqual(OfferRow.order, [.monthly, .yearly, .lifetime]); XCTAssertEqual(Store.planned.map(\.plan), OfferRow.order, "not in the order of the page")
    }

    /// The IDs, which can never be changed once they are made, and the names Apple shows in its own sheets and in Settings
    /// (APPSTORE.md, step 4). There is one app, so they say Cursive and how it is paid.
    func testTheIDsAndTheNames() throws {
        XCTAssertEqual(Offer.Plan.allCases.map(\.id), ["app.cursive.monthly", "app.cursive.yearly", "app.cursive.lifetime"])
        XCTAssertEqual(Offer.Plan.allCases.map(\.id).map(Offer.Plan.init(id:)), Offer.Plan.allCases); XCTAssertNil(Offer.Plan(id: "yearly"))
        let file = try File.read(), group = try XCTUnwrap(file.subscriptionGroups.first)
        XCTAssertEqual(file.subscriptionGroups.count, 1); XCTAssertEqual([group.name] + group.localizations.map(\.displayName), ["Cursive", "Cursive"])
        for item in file.sold {
            let name = "Cursive \(try XCTUnwrap(Offer.Plan(id: item.productID)).name)"
            XCTAssertEqual([item.referenceName] + item.localizations.map(\.displayName), [name, name])
        }
    }

    /// The two tables in APPSTORE.md, step 4, are typed into App Store Connect by hand. They say what the test App Store
    /// says, letter for letter, and Apple takes it: a name of 2 to 30 characters, a description of 2 to 45.
    func testTheStepsSayTheSame() throws {
        let top = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let steps = try String(contentsOf: top.appending(path: "APPSTORE.md"), encoding: .utf8).components(separatedBy: "\n"), sold = try File.read().sold
        // A row of both tables, in the order of their columns: yearly, monthly, then lifetime.
        func row(_ name: String) -> [String] {
            steps.filter { $0.hasPrefix("| \(name) |") }.flatMap { $0.split(separator: "|").dropFirst().map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " `")) } }
        }
        let items = try [Offer.Plan.yearly, .monthly, .lifetime].map { plan in try XCTUnwrap(sold.first { $0.productID == plan.id }) }, words = items.flatMap(\.localizations)
        XCTAssertEqual(row("Product ID"), items.map(\.productID)); XCTAssertEqual(row("Reference name"), items.map(\.referenceName))
        XCTAssertEqual(row("Price (United States)"), items.map { "$\($0.displayPrice)" })
        XCTAssertEqual(row("Display name"), words.map(\.displayName)); XCTAssertEqual(row("Description"), words.map(\.description))
        // The one price that rises, as the app says it: the day, and what it becomes.
        let rise = try XCTUnwrap(LaunchSale.live.regular[.lifetime]), date = try XCTUnwrap(LaunchSale.live.date(calendar: utc))
        let on = date.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: Locale(identifier: "en_US"), calendar: utc, timeZone: utc.timeZone))
        XCTAssertEqual(steps.filter { $0.hasPrefix("- [ ] Lifetime: Price Schedule") && $0.contains("\(on), **\(rise.formatted(dollars))**") }.count, 1, "the rise is not planned as the app says it")
        for w in words { XCTAssertTrue((2...30).contains(w.displayName.count), w.displayName); XCTAssertTrue((2...45).contains(w.description.count), w.description) }
    }
}
