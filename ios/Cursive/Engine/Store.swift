import StoreKit

/// Cursive Pro, with StoreKit 2. Purchases are checked on this phone; there is no server.
@MainActor @Observable final class Store {
    static let monthly = "app.cursive.pro.monthly", yearly = "app.cursive.pro.yearly"
    var products: [Product] = []
    var pro = false
    var trialAvailable = false
    var busy = false
    var problem: String?
    @ObservationIgnored private var updates: Task<Void, Never>?

    init() {
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let t) = update { await t.finish() }
                await self?.refresh()
            }
        }
    }

    func load() async {
        do { products = try await Product.products(for: [Self.yearly, Self.monthly]).sorted { $0.price > $1.price } }
        catch { problem = "The App Store could not be reached." }
        trialAvailable = await products.first?.subscription?.isEligibleForIntroOffer ?? false
        await refresh()
    }

    func refresh() async {
        var active: Transaction?
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let t) = entitlement, [Self.monthly, Self.yearly].contains(t.productID), t.revocationDate == nil { active = t }
        }
        pro = active != nil
        await TrialReminder.refresh(active)
    }

    func buy(_ product: Product) async {
        busy = true; defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let t)): await t.finish(); await refresh(); trialAvailable = false
            case .success(.unverified): problem = "The purchase could not be verified."
            case .pending: problem = "The purchase is waiting for approval."
            case .userCancelled: break
            @unknown default: break
            }
        } catch { problem = error.localizedDescription }
    }

    func restore() async {
        busy = true; defer { busy = false }
        do { try await AppStore.sync() } catch { problem = "Nothing could be restored." }
        await refresh()
    }
}

extension Product {
    /// "$29.99 a year".
    var perPeriod: String {
        guard let p = subscription?.subscriptionPeriod else { return displayPrice }
        let unit = switch p.unit { case .day: "day"; case .week: "week"; case .month: "month"; case .year: "year"; @unknown default: "period" }
        return p.value == 1 ? "\(displayPrice) a \(unit)" : "\(displayPrice) every \(p.value) \(unit)s"
    }
    /// "7 days", for a free trial.
    var trial: String? {
        guard let offer = subscription?.introductoryOffer, offer.paymentMode == .freeTrial else { return nil }
        let p = offer.period
        let (n, unit) = switch p.unit { case .day: (p.value, "day"); case .week: (p.value * 7, "day"); case .month: (p.value, "month"); case .year: (p.value, "year"); @unknown default: (p.value, "period") }
        return "\(n) \(unit)\(n == 1 ? "" : "s")"
    }
}
