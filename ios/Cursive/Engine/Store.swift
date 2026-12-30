import StoreKit

/// Paying for Cursive, with StoreKit 2. Purchases are checked on this phone; there is no server.
@MainActor @Observable final class Store {
    static let monthly = Offer.Plan.monthly.id, yearly = Offer.Plan.yearly.id, lifetime = Offer.Plan.lifetime.id
    var products: [Product] = []
    /// The plans for sale, as the App Store prices them.
    private(set) var offers: [Offer] = []
    /// As it was known last time until it has been read, so that nobody who has paid is shown a price meanwhile.
    var pro = PayGate.paid
    /// Which plan is paid for.
    private(set) var plan: Offer.Plan?
    /// All the membership page says about it. Nil until read, and without one.
    private(set) var membership: Membership?
    /// Bought for good while a subscription still renews, or is only waiting for its card to work: it would be charged
    /// again for nothing.
    private(set) var payingTwice = false
    var busy = false
    var problem: String?
    /// The purchases have been read, so `pro` is known.
    private(set) var checked = false
    /// Bumped when someone known not to have paid now has: bought, restored, or allowed by a parent.
    private(set) var arrived = 0
    @ObservationIgnored private var updates: [Task<Void, Never>] = []
    /// When the App Store last gave its prices.
    @ObservationIgnored private var priced = Date.distantPast
    /// The purchases are read again and again, and the readings overlap. One that began before the one whose answer stands
    /// is out of date and changes nothing: somebody who has just paid would stand before the prices again.
    @ObservationIgnored private var readings = 0
    @ObservationIgnored private var stands = 0
    @ObservationIgnored private var told = 0
    @ObservationIgnored private var running: [Int: Task<Void, Never>] = [:]
    /// Paid for and verified, and not yet in the App Store's list, which can lag behind.
    @ObservationIgnored private var inHand: [String: Transaction] = [:]
    /// What that list said last. It still stands while the App Store does not answer.
    @ObservationIgnored private var listed: Paid = (nil, nil)
    /// The subscription that is known not to go on.
    @ObservationIgnored private var cancelled: UInt64?
    typealias Paid = (once: Transaction?, active: Transaction?)
    /// Asks for the list. Tests put one in its place that lags, or never answers.
    @ObservationIgnored var list: @Sendable (_ member: Bool) async -> Paid? = { await Store.counted(member: $0) }

    init() {
        #if DEBUG
        pro = Self.switched(pro)
        #endif
        updates = [
            Task { [weak self] in
                for await update in Transaction.updates {
                    if case .verified(let t) = update { self?.inHand[t.productID] = t; await t.finish() }
                    await self?.refresh()
                }
            },
            // Cancelled or taken back, here or in the iPhone's Settings, or a card refused: nothing new is bought then.
            Task { [weak self] in for await _ in Product.SubscriptionInfo.Status.updates { await self?.refresh() } },
            // Another country's App Store: another currency.
            Task { [weak self] in for await _ in Storefront.updates { await self?.load() } },
        ]
    }

    /// Products, at most `limit` seconds of waiting: with none by then (no network, or none sold here) a plain problem
    /// line, so the paywall never waits for ever.
    func load(limit: Double = 8) async {
        // With prices to show, newer ones come in quietly.
        let first = offers.isEmpty
        if first { busy = true }
        #if DEBUG
        // -slowstore: the App Store takes twelve seconds, to see the paywall wait.
        if Dump.args.contains("-slowstore") { try? await Task.sleep(for: .seconds(12)) }
        #endif
        let ids = Offer.Plan.allCases.map(\.id)
        let found = await Self.answer(within: limit) { try? await Product.products(for: ids) }
        if let found, !found.isEmpty { products = found.sorted { $0.price < $1.price }; offers = products.compactMap(Offer.init); priced = .now; problem = nil }
        else if products.isEmpty { problem = tr("Prices could not be loaded. Check your connection and try again.") }
        #if DEBUG
        if products.isEmpty, Self.trying { offers = Self.planned; priced = .now; problem = nil }
        #endif
        if first { busy = false }   // the prices are known, or not to be had: reading the purchases must not hold the button
        await refresh()
    }

    /// As a page with prices opens: the app can stay in memory for weeks, and a price can rise meanwhile.
    func freshen() async { if offers.isEmpty || Date.now.timeIntervalSince(priced) > 3_600 { await load() } }

    /// What `work` gives, or nil after `limit` seconds even when it never ends. Not a task group: that waits for all its
    /// tasks, and a request to the App Store can go on after it is cancelled.
    nonisolated static func answer<T: Sendable>(within limit: Double, _ work: @escaping @Sendable () async -> T?) async -> T? {
        let (answers, give) = AsyncStream<T?>.makeStream()
        let asked = Task { give.yield(await work()) }, late = Task { try? await Task.sleep(for: .seconds(limit)); give.yield(nil) }
        defer { asked.cancel(); late.cancel() }
        for await answer in answers { return answer }
        return nil
    }

    /// Reads what is paid for, in a task of its own: cut off (a page that is left, a background run out of time), the App
    /// Store's list ends early and would say that nothing was bought. A reading that is overtaken waits for the one whose
    /// answer stands: that one may still be finding out whether an old subscription goes on, and `buy` has to say so.
    func refresh() async {
        readings += 1; let mine = readings, reading = Task { await read(mine); running[mine] = nil }
        running[mine] = reading; await reading.value
        while told < mine, stands > mine, let newer = running[stands] { await newer.value }
    }
    private func read(_ mine: Int) async {
        let member = PayGate.paid, list = list
        let found = await Self.answer(within: 8) { await list(member) }
        guard mine > stands else { return }
        if let found { listed = found }
        // What was bought just now comes on top of the list. A year over a month starts at once, and the month is over; a
        // month over a year only starts when the year ends.
        var (once, active) = listed, bought = false
        for id in [Self.lifetime, Self.yearly, Self.monthly] {
            guard let t = inHand[id] else { continue }
            let there = id == Self.lifetime ? once : active
            // The list has it by now, or one bought after it.
            if there?.productID == id || there?.purchaseDate ?? .distantPast > t.purchaseDate { inHand[id] = nil; continue }
            guard t.revocationDate == nil, !t.isUpgraded, t.expirationDate ?? .distantFuture > .now else { continue }
            if id == Self.lifetime { once = t } else if active == nil || id == Self.yearly { active = t } else { continue }
            bought = true
        }
        // No answer, and nothing bought just now: what was known stays.
        #if DEBUG
        let said = found != nil || bought || Dump.args.contains("-pro") || Dump.args.contains("-notpro")
        #else
        let said = found != nil || bought
        #endif
        guard said else { checked = true; return }
        stands = mine
        let unpaid = checked && !pro, paid = once ?? active
        plan = paid.flatMap { Offer.Plan(id: $0.productID) }
        #if DEBUG
        let pretended = paid == nil && Self.trying ? Self.kept() : nil
        if let pretended { plan = pretended.plan }
        #endif
        pro = plan != nil
        #if DEBUG
        pro = Self.switched(pro)
        #endif
        PayGate.paid = pro; checked = true
        if unpaid, pro { arrived += 1 }
        // The app is open from here on; how the payments go on may take the App Store a moment longer.
        let seen = plan
        // Beside Lifetime, one whose card was refused no longer counts, yet it is charged for as soon as the card works.
        let over = once != nil && active == nil
        if over { active = await Self.answer(within: 3) { await Self.ended() } }
        var status: Product.SubscriptionInfo.Status?
        if let active { status = await Self.answer(within: 3) { await active.subscriptionStatus } }
        // Something else was bought meanwhile, and read after this.
        guard plan == seen, mine > told else { return }
        told = mine
        // Without an answer it is taken to renew, unless it was known not to: better told once too often than charged twice.
        let info = try? status?.renewalInfo.payloadValue
        if let info, let active { cancelled = info.willAutoRenew ? nil : active.id }
        // One that still runs was only missing in the list.
        if over, let info, !info.isInBillingRetry, active?.expirationDate ?? .distantPast < .now { active = nil }
        let ends = active != nil && active?.id == cancelled
        payingTwice = once != nil && active != nil && !ends
        #if DEBUG
        // -pro with nothing bought: a year bought today, so the page has something to say.
        if pro, paid == nil { membership = pretended ?? membership ?? .pretended(.yearly, since: Clock.now); return }
        #endif
        guard pro, let paid, let plan else { membership = nil; return }
        if once != nil { membership = Membership(once: paid, beside: active, renews: payingTwice, known: active == nil || info != nil || ends) }
        // Without an answer, what was read of the same purchase before still stands.
        else if status != nil || membership?.transaction != paid.id { membership = Membership(paid, plan: plan, status: status, like: offers.first?.format) }
    }

    /// A subscription whose last known day has passed with nobody saying that it is over: the phone had no signal since, and
    /// the App Store may well have been paid for the next month. Someone deep in the hills must not stand before the prices.
    nonisolated private static func unheard(member: Bool) async -> Transaction? {
        for plan in [Offer.Plan.yearly, .monthly] {
            guard case .verified(let t) = await Transaction.latest(for: plan.id), t.revocationDate == nil, !t.isUpgraded, let ends = t.expirationDate else { continue }
            if ends > .now { return t }
            guard member else { continue }
            let status = await answer(within: 3) { await t.subscriptionStatus }, info = try? status?.renewalInfo.payloadValue
            if lasts(after: ends, renews: info.map { $0.willAutoRenew && $0.expirationReason == nil && !$0.isInBillingRetry }) { return t }
        }
        return nil
    }
    /// For two weeks, unless it is known not to go on. `renews` is nil when the App Store said nothing.
    nonisolated static func lasts(after ends: Date, renews: Bool?, now: Date = .now) -> Bool { renews != false && now.timeIntervalSince(ends) < 14 * 86_400 }

    /// A subscription that is over because the card was refused, while the App Store still tries to be paid for it, for up
    /// to 60 days. It is not among the purchases that count.
    nonisolated private static func ended() async -> Transaction? {
        var last: Transaction?
        for plan in [Offer.Plan.yearly, .monthly] {
            guard case .verified(let t) = await Transaction.latest(for: plan.id), t.revocationDate == nil, !t.isUpgraded, let ends = t.expirationDate, Date.now.timeIntervalSince(ends) < 60 * 86_400 else { continue }
            if ends > last?.expirationDate ?? .distantPast { last = t }
        }
        return last
    }
    /// The App Store's list, and when that is empty the last purchases themselves: it can be empty by mistake.
    nonisolated static func counted(member: Bool) async -> Paid {
        var active: Transaction?, once: Transaction?
        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let t) = entitlement, t.revocationDate == nil else { continue }
            if t.productID == Offer.Plan.lifetime.id { once = t }
            else if [Offer.Plan.monthly.id, Offer.Plan.yearly.id].contains(t.productID), t.purchaseDate > active?.purchaseDate ?? .distantPast { active = t }
        }
        if once == nil, active == nil {
            if case .verified(let t) = await Transaction.latest(for: Offer.Plan.lifetime.id), t.revocationDate == nil { once = t }
            else { active = await unheard(member: member) }
        }
        return (once, active)
    }

    func buy(_ offer: Offer) async {
        if let product = products.first(where: { $0.id == offer.id }) { await buy(product); return }
        #if DEBUG
        if Self.trying {
            busy = true; try? await Task.sleep(for: .seconds(1)); busy = false
            let kept = UserDefaults.standard
            kept.set(offer.plan.rawValue, forKey: Self.tried); kept.set(Clock.now, forKey: Self.triedSince); kept.removeObject(forKey: Self.triedEnds)
            await refresh()
        }
        #endif
    }

    #if DEBUG
    /// -notpro: the paywall as a new customer sees it, whatever the simulator's StoreKit test account holds. -pro: as a
    /// paying customer sees it. From the start, and also where the App Store never answers.
    private static func switched(_ pro: Bool) -> Bool { Dump.args.contains("-pro") || pro && !Dump.args.contains("-notpro") }

    /// A build put on a phone by hand has no App Store products to sell. It shows the planned prices, and "buying" one
    /// charges nothing and is kept on this phone, so the whole way in, and out again, can be tried. Not in a release
    /// build; under UI tests only with -trybuy.
    static let trying = Dump.args.contains("-trybuy") || Dump.byHand
    /// What was "bought", the day, and once it is cancelled its last day.
    static let tried = "triedPlan", triedSince = "triedSince", triedEnds = "triedEnds"
    static let planned: [Offer] = {
        let dollars = Decimal.FormatStyle.Currency(code: "USD", locale: Locale(identifier: "en_US"))
        return [Offer(plan: .monthly, price: 999 / 100, format: dollars), Offer(plan: .yearly, price: 4999 / 100, format: dollars), Offer(plan: .lifetime, price: 80, format: dollars)]
    }()
    /// The prices shown are the planned ones: the page says that nothing is charged.
    var pretending: Bool { products.isEmpty && !offers.isEmpty }
    /// The pretended purchase, as it was kept. One from before its day was kept counts as bought today.
    private static func kept() -> Membership? {
        let kept = UserDefaults.standard
        guard let plan = kept.string(forKey: tried).flatMap(Offer.Plan.init(rawValue:)) else { return nil }
        let since = kept.object(forKey: triedSince) as? Date ?? Clock.now
        kept.set(since, forKey: triedSince)
        return .pretended(plan, since: since, ends: kept.object(forKey: triedEnds) as? Date)
    }
    /// Cancelling a pretended membership, and taking it back: what Apple's own page does for a real one. A real one is
    /// left alone.
    func pretendCancel() { pretend(ends: membership?.until) }
    func pretendRenew() { pretend(ends: nil) }
    private func pretend(ends: Date?) {
        guard let m = membership, m.transaction == nil, m.plan != .lifetime else { return }
        if Self.trying { UserDefaults.standard.set(ends, forKey: Self.triedEnds) }
        membership = .pretended(m.plan, since: m.since, ends: ends)
    }
    /// Bumped to start again from the first screen, unpaid.
    private(set) var startsAgain = 0
    func startAgain() async {
        for key in [Self.tried, Self.triedSince, Self.triedEnds, FirstRunGate.key, FirstRunGate.pricesKey, Here.explainedKey, Taste.key] { UserDefaults.standard.removeObject(forKey: key) }
        await refresh(); await load(); startsAgain += 1
    }
    #endif

    func buy(_ product: Product) async {
        busy = true; defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let t)): inHand[t.productID] = t; await t.finish(); await refresh()
            case .success(.unverified): problem = tr("The purchase could not be verified.")
            case .pending: problem = tr("The purchase is waiting for approval.")
            case .userCancelled: break
            @unknown default: break
            }
        } catch { problem = error.localizedDescription }
    }

    func restore() async {
        busy = true; defer { busy = false }
        do { try await AppStore.sync() } catch { problem = tr("Nothing could be restored."); return }
        await refresh()
        if !pro { problem = tr("No purchase was found for this Apple Account.") }
    }
}

/// What the person pays for and how it goes on, as the App Store has it.
struct Membership: Equatable, Sendable {
    var plan: Offer.Plan
    /// When the next payment is due, or the last day once it was cancelled. While a payment fails, the day it is over
    /// unless that goes through. Nil for Lifetime.
    var until: Date?
    /// It goes on by itself. False once cancelled, and with Lifetime unless a subscription still renews beside it.
    var renews: Bool
    /// The next payment, as the App Store prints it. Nil when it is not known.
    var price: String?
    /// The App Store could not charge the card and is trying again.
    var failing: Bool
    /// The plan it changes to at the next renewal, when another one was chosen.
    var changesTo: Offer.Plan?
    /// The day the first payment was made.
    var since: Date
    /// Apple's own number for the subscription group, for the page where Apple cancels it. With Lifetime, that of a
    /// subscription which still runs beside it.
    var group: String?
    /// The App Store's number for the purchase, to ask for a refund. Nil for a pretended one.
    var transaction: UInt64?
    /// The App Store has said whether it goes on. Until it has, `renews` is only taken to be true, so that it can be
    /// cancelled, and the page does not say it: someone who has cancelled must not read that it renews.
    var known = true

    /// Two short plain lines for the page: the plan, and what happens next.
    func lines(calendar: Calendar = .current, locale: Locale = Tongue.locale) -> (title: String, detail: String) {
        let day = until?.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: locale, calendar: calendar, timeZone: calendar.timeZone))
        let detail = if plan == .lifetime {
            if !renews { tr("Yours for good. Nothing renews.") }
            else if known { tr("Yours for good, but your subscription still renews. Cancel it to avoid another charge.") }
            else { tr("Yours for good. If your subscription still renews, cancel it.") }
        }
        else if !renews { day.map { tr("Ends \($0). You keep Cursive until then.") } ?? tr("Cancelled. It does not renew.") }
        else if failing { tr("Your last payment did not go through. Update your card to keep Cursive.") }
        else if !known, let day { tr("Paid until \(day).") }
        else if let day { Self.next(changesTo, day, price) }
        else { tr("Renews by itself until you cancel.") }
        return (plan.name, detail)
    }
    /// A whole sentence for each: what it goes on as, the day, and the price where it is known.
    private static func next(_ to: Offer.Plan?, _ day: String, _ price: String?) -> String {
        switch to {
        case .monthly: price.map { tr("Changes to Monthly on \(day) for \($0).") } ?? tr("Changes to Monthly on \(day).")
        case .yearly: price.map { tr("Changes to Yearly on \(day) for \($0).") } ?? tr("Changes to Yearly on \(day).")
        // Nothing renews into Lifetime: it is bought.
        case .lifetime, nil: price.map { tr("Renews \(day) for \($0).") } ?? tr("Renews \(day).")
        }
    }
}

extension Membership {
    /// A subscription, as the App Store has it. Without its answer about the next payment it is taken to go on: to read
    /// "Ends" and be charged all the same would be the worse mistake. The page then says only until when it is paid.
    init(_ t: Transaction, plan: Offer.Plan, status: Product.SubscriptionInfo.Status?, like format: Decimal.FormatStyle.Currency?) {
        let info = try? status?.renewalInfo.payloadValue, renews = info?.willAutoRenew ?? true
        let failing = status?.state == .inGracePeriod || info?.isInBillingRetry == true
        let due = failing ? info?.gracePeriodExpirationDate : renews ? info?.renewalDate : nil, next = info?.autoRenewPreference.flatMap(Offer.Plan.init(id:))
        self.init(plan: plan, until: due ?? t.expirationDate, renews: renews, price: renews ? Self.printed(info?.renewalPrice, info?.currency, like: format) : nil,
                  failing: failing, changesTo: renews && next != plan ? next : nil, since: t.originalPurchaseDate, group: t.subscriptionGroupID, transaction: t.id, known: info != nil)
    }
    /// Bought for good, with the subscription that still runs beside it, if any, and whether that one goes on.
    init(once t: Transaction, beside active: Transaction?, renews: Bool, known: Bool) {
        self.init(plan: .lifetime, renews: renews, failing: false, since: min(t.originalPurchaseDate, active?.originalPurchaseDate ?? t.originalPurchaseDate),
                  group: active?.subscriptionGroupID, transaction: t.id, known: known)
    }
    /// An amount in the style the App Store gives its prices in, once they are read and in the same money.
    static func printed(_ amount: Decimal?, _ currency: Locale.Currency?, like format: Decimal.FormatStyle.Currency?) -> String? {
        guard let amount, let currency else { return nil }
        if let format, Locale.Currency(format.currencyCode) == currency { return amount.money(format) }
        return amount.money(.currency(code: currency.identifier))
    }

    #if DEBUG
    /// What a pretended purchase reads like: the next payment a month or a year after the day it was bought, and one more
    /// each time that day has passed. Cancelled, it is there until `ends` and then gone.
    @MainActor static func pretended(_ plan: Offer.Plan, since: Date, ends: Date? = nil, now: Date = Clock.now, calendar: Calendar = .current) -> Membership? {
        if plan == .lifetime { return Membership(plan: plan, renews: false, failing: false, since: since) }
        if let ends { return now < ends ? Membership(plan: plan, until: ends, renews: false, failing: false, since: since) : nil }
        let next = (1...1200).lazy.compactMap { calendar.date(byAdding: plan == .yearly ? .year : .month, value: $0, to: since) }.first { $0 > now }
        return Membership(plan: plan, until: next, renews: true, price: Store.planned[plan]?.shown, failing: false, since: since)
    }
    #endif
}
