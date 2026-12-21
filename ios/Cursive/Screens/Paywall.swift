import StoreKit
import SwiftUI

/// Cursive Pro. The trial, the price and how to cancel are said plainly before anyone pays (Apple guideline 3.1.2).
struct Paywall: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var choice = Store.yearly
    @State private var manage = false
    @State private var privacy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Kit.gap) {
                Text("Cursive Pro").font(Kit.title()).foregroundStyle(Kit.ink).padding(.top, 24)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(["Unlimited places every day", "Plans for groups of any size", "Every kind of place: waterfalls, hot springs, record shops and more",
                             "Search up to 80 km away", "Save places for later"], id: \.self) { Label($0, systemImage: "checkmark") }
                }
                .font(Kit.body).foregroundStyle(Kit.ink)
                if store.pro {
                    Text("Cursive Pro is on. Thank you.").font(Kit.headline).foregroundStyle(Kit.ink)
                } else if store.products.isEmpty {
                    Text(store.problem ?? "Loading prices…").font(Kit.body).foregroundStyle(Kit.muted)
                } else {
                    KitChoice(options: store.products.map { ($0.id, $0.id == Store.yearly ? "Yearly" : "Monthly") }, selection: $choice)
                    if let p = store.products.first(where: { $0.id == choice }) {
                        Text(p.perPeriod + (p.id == Store.yearly ? ", about \(monthly(p)) a month" : "")).font(Kit.headline).foregroundStyle(Kit.ink)
                        KitButton(text: store.trialAvailable && p.trial != nil ? "Start free trial" : "Subscribe", busy: store.busy) { Task { await store.buy(p) } }
                        Text(terms(p)).font(Kit.tiny).foregroundStyle(Kit.muted)
                    }
                }
                if let problem = store.problem, !store.products.isEmpty { Text(problem).font(Kit.small).foregroundStyle(Kit.ink) }
                HStack(spacing: 18) {
                    Button("Restore") { Task { await store.restore() } }
                    Button("Manage") { manage = true }
                    Link("Terms", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                    Button("Privacy") { privacy = true }
                }
                .font(Kit.small.weight(.medium)).foregroundStyle(Kit.ink).buttonStyle(.plain)
                KitButton(text: "Not now", style: .quiet) { dismiss() }
            }
            .padding(Kit.margin)
        }
        .manageSubscriptionsSheet(isPresented: $manage)
        .alert("Privacy", isPresented: $privacy) {} message: {
            Text("Cursive keeps your saved places and history on this phone. Your location is used on this phone to search Apple Maps, OpenStreetMap and Wikimedia Commons, and is not stored by Cursive.")
        }
    }

    private func monthly(_ p: Product) -> String { (p.price / 12).formatted(p.priceFormatStyle) }

    private func terms(_ p: Product) -> String {
        let renew = "Cursive Pro renews automatically at \(p.perPeriod) until you cancel. Cancel any time in Settings > Apple Account > Subscriptions, at least 24 hours before the end of the current period. Payment is charged to your Apple Account."
        guard store.trialAvailable, let trial = p.trial else { return renew }
        return "Free for \(trial), then \(p.perPeriod). If you cancel at least 24 hours before the trial ends, you pay nothing. " + renew
    }
}
