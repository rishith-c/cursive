import Foundation
import StoreKit
import SwiftUI

/// One way to pay for Cursive, in the App Store's own numbers.
struct Offer: Identifiable, Equatable, Sendable {
    /// In the order they stand on the paywall.
    enum Plan: String, CaseIterable, Sendable {
        case monthly, yearly, lifetime
        /// The App Store's product ID. Once made there it can never be changed (APPSTORE.md, step 4).
        var id: String { "app.cursive.\(rawValue)" }
        /// The plan sold under this ID.
        init?(id: String) {
            guard let plan = Self.allCases.first(where: { $0.id == id }) else { return nil }
            self = plan
        }
        var name: String { switch self { case .monthly: tr("Monthly"); case .yearly: tr("Yearly"); case .lifetime: tr("Lifetime") } }
        /// What stands beside the price.
        var per: String { switch self { case .lifetime: tr("once"); case .yearly: tr("a year"); case .monthly: tr("a month") } }
    }
    var plan: Plan
    var price: Decimal
    var format: Decimal.FormatStyle.Currency
    var id: String { plan.id }
    /// "$79"; "79,99 €" where the App Store's price has cents.
    var shown: String { price.money(format) }
    /// What a day of it comes to, "14¢", rounded up so that it never sounds cheaper than it is: a year of Yearly, five of
    /// Lifetime. Not a price that is charged.
    var day: String? {
        let days: Decimal
        switch plan { case .monthly: return nil; case .yearly: days = 365; case .lifetime: days = 1826 }
        let asked = NumberFormatter(); asked.numberStyle = .currency; asked.currencyCode = format.currencyCode
        var part = price / days, up = Decimal(); NSDecimalRound(&up, &part, asked.maximumFractionDigits, .up)
        return up < 1 && ["USD", "CAD", "AUD", "NZD"].contains(format.currencyCode) ? "\((up * 100).formatted(.number.locale(format.locale)))¢" : up.formatted(format)
    }
    /// The amount to be read first: its currency and cents small and raised, in the order the App Store writes them.
    func display(_ size: CGFloat) -> AttributedString {
        var s = price.whole ? price.formatted(format.precision(.fractionLength(0)).attributed) : price.formatted(format.attributed)
        for run in s.runs {
            // A sign of one letter is raised, "CHF" is a word beside the number.
            let small = run.numberPart != .integer, sign = run.numberSymbol == .currency && s.characters[run.range].count > 1
            s[run.range].font = Kit.font("Manrope", small ? size * 0.45 : size, 750, .largeTitle)
            if small, !sign { s[run.range].baselineOffset = size * 0.36 }
        }
        return s
    }

    init(plan: Plan, price: Decimal, format: Decimal.FormatStyle.Currency) {
        self.plan = plan; self.price = price; self.format = format
    }
    init?(_ p: Product) {
        guard let plan = Plan(id: p.id) else { return nil }
        self.init(plan: plan, price: p.price, format: p.priceFormatStyle)
    }

    /// How it is paid, by the button (Apple guideline 3.1.2): what is charged today, that it goes on until it is
    /// cancelled, and how to stop it. Each is one line at the normal text size.
    var terms: (first: String, second: String?) {
        switch plan {
        case .lifetime: (tr("\(shown) today. No renewals."), nil)
        case .yearly: (tr("\(shown) today, then every year until you cancel."), tr("Cancel at least a day before it renews."))
        case .monthly: (tr("\(shown) today, then every month until you cancel."), tr("Cancel at least a day before it renews."))
        }
    }
    var action: String { switch plan { case .lifetime: tr("Get Cursive for life"); case .yearly: tr("Get Cursive yearly"); case .monthly: tr("Get Cursive monthly") } }
}

extension [Offer] {
    subscript(plan: Offer.Plan) -> Offer? { first { $0.plan == plan } }
}

extension Decimal {
    var whole: Bool { var a = self, b = Decimal(); NSDecimalRound(&b, &a, 0, .plain); return b == self }
    /// As the App Store writes it, with no ".00" behind a whole amount.
    func money(_ format: FormatStyle.Currency) -> String { formatted(whole ? format.precision(.fractionLength(0)) : format) }
}

/// The launch prices. They are a real sale: on `rises` the App Store's prices go up to `regular`, a rise planned in App
/// Store Connect before the app is released (APPSTORE.md, steps 4 and 10; why it must be real: docs/pricing.md). A saving
/// is said only while the App Store's own price is the lower one, so none is ever shown that is not there. To move the
/// sale, change the date here and there together.
struct LaunchSale: Sendable {
    /// The first day of the regular prices, year-month-day.
    var rises: String
    /// United States prices; elsewhere the regular price is not known here, and nothing is said.
    var regular: [Offer.Plan: Decimal]

    static let live = LaunchSale(rises: "2027-04-01", regular: [.lifetime: 119])

    /// Midnight, where the person is. The day is one of the common calendar, whichever one the iPhone is set to: 2027 in the
    /// Japanese one is two thousand years away.
    func date(calendar: Calendar = .current) -> Date? {
        let p = rises.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: calendar.timeZone, year: p[0], month: p[1], day: p[2]).date : nil
    }

    /// The whole percent off, rounded down, and the price it will be.
    func saving(_ offer: Offer) -> (percent: Int, regular: String)? {
        guard offer.format.currencyCode == "USD", let full = regular[offer.plan], full > offer.price else { return nil }
        let part = NSDecimalNumber(decimal: (1 - offer.price / full) * 100).doubleValue
        return part >= 1 ? (Int(part), full.money(offer.format)) : nil
    }

    /// Whether the sale is on: before its day, and with every plan in it really cheaper now.
    func on(_ offers: [Offer], now: Date = Clock.now, calendar: Calendar = .current) -> Bool {
        guard let end = date(calendar: calendar), now < end else { return false }
        return regular.keys.allSatisfy { plan in offers[plan].flatMap(saving) != nil }
    }
}
