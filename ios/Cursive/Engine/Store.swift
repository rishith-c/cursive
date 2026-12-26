import StoreKit
import UserNotifications

/// Cursive Pro, with StoreKit 2. Purchases are checked on this phone; there is no server.
@MainActor @Observable final class Store {
    static let monthly = "app.cursive.pro.monthly", yearly = "app.cursive.pro.yearly"
    var products: [Product] = []
    var pro = false
    var trialAvailable = false
    var busy = false
    var problem: String?
    /// The purchases have been read, so `pro` is known.
    private(set) var checked = false
    @ObservationIgnored private var updates: Task<Void, Never>?

    init() {
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let t) = update { await t.finish() }
                await self?.refresh()
            }
        }
    }

    /// Products, at most `limit` seconds of waiting: with none by then (no network, or none sold here) a plain problem
    /// line, so the paywall never waits for ever.
    func load(limit: Double = 8) async {
        busy = true
        #if DEBUG
        // -slowstore: the App Store takes twelve seconds, to see the paywall wait.
        if Dump.args.contains("-slowstore") { try? await Task.sleep(for: .seconds(12)) }
        #endif
        let found = await Self.answer(within: limit) { try? await Product.products(for: [Self.yearly, Self.monthly]) }
        if let found, !found.isEmpty { products = found.sorted { $0.price > $1.price }; problem = nil }
        else if products.isEmpty { problem = "Prices could not be loaded. Check your connection and try again." }
        let plan = products.first?.subscription
        trialAvailable = plan == nil ? false : await Self.answer(within: limit) { await plan?.isEligibleForIntroOffer } ?? false
        busy = false   // the prices are known, or not to be had: reading the purchases must not hold the button
        await refresh()
    }

    /// What `work` gives, or nil after `limit` seconds even when it never ends. Not a task group: that waits for all its
    /// tasks, and a request to the App Store can go on after it is cancelled.
    nonisolated static func answer<T: Sendable>(within limit: Double, _ work: @escaping @Sendable () async -> T?) async -> T? {
        let (answers, give) = AsyncStream<T?>.makeStream()
        let asked = Task { give.yield(await work()) }, late = Task { try? await Task.sleep(for: .seconds(limit)); give.yield(nil) }
        defer { asked.cancel(); late.cancel() }
        for await answer in answers { return answer }
        return nil
    }

    /// iOS's question about notifications, for the reminder before the trial is paid for; then the reminder itself.
    func askToRemind() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        await refresh()
    }

    func refresh() async {
        var active: Transaction?
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let t) = entitlement, [Self.monthly, Self.yearly].contains(t.productID), t.revocationDate == nil { active = t }
        }
        pro = active != nil; checked = true
        #if DEBUG
        // -notpro: the paywall as a new customer sees it, whatever the simulator's StoreKit test account holds.
        if Dump.args.contains("-notpro") { pro = false }
        // -pro: as a paying customer sees it.
        if Dump.args.contains("-pro") { pro = true }
        #endif
        await TrialReminder.refresh(active)
    }

    /// True when it started a free trial.
    @discardableResult func buy(_ product: Product) async -> Bool {
        busy = true; defer { busy = false }
        // Read before: the finished purchase does not always carry its offer yet.
        let trial = trialAvailable && product.trial != nil
        do {
            switch try await product.purchase() {
            case .success(.verified(let t)): await t.finish(); await refresh(); trialAvailable = false; return trial
            case .success(.unverified): problem = "The purchase could not be verified."
            case .pending: problem = "The purchase is waiting for approval."
            case .userCancelled: break
            @unknown default: break
            }
        } catch { problem = error.localizedDescription }
        return false
    }

    func restore() async {
        busy = true; defer { busy = false }
        do { try await AppStore.sync() } catch { problem = "Nothing could be restored."; return }
        await refresh()
        if !pro { problem = "No purchase was found for this Apple Account." }
    }
}

extension Product {
    /// "$29.99 a year".
    var perPeriod: String {
        subscription == nil ? displayPrice : "\(displayPrice) \(period)"
    }
    /// "$29.99 / year".
    var priceAndPeriod: String {
        guard let p = subscription?.subscriptionPeriod else { return displayPrice }
        return p.value == 1 ? "\(displayPrice) / \(unit(p))" : perPeriod
    }
    /// "a year".
    var period: String {
        guard let p = subscription?.subscriptionPeriod else { return "" }
        return p.value == 1 ? "a \(unit(p))" : "every \(p.value) \(unit(p))s"
    }
    private func unit(_ p: SubscriptionPeriod) -> String {
        switch p.unit { case .day: "day"; case .week: "week"; case .month: "month"; case .year: "year"; @unknown default: "period" }
    }
    /// "7 days", for a free trial.
    var trial: String? {
        guard let offer = subscription?.introductoryOffer, offer.paymentMode == .freeTrial else { return nil }
        let p = offer.period
        let (n, unit) = switch p.unit { case .day: (p.value, "day"); case .week: (p.value * 7, "day"); case .month: (p.value, "month"); case .year: (p.value, "year"); @unknown default: (p.value, "period") }
        return "\(n) \(unit)\(n == 1 ? "" : "s")"
    }
}
