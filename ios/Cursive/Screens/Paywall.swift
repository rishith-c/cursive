import StoreKit
import SwiftUI

/// Cursive Pro. The trial, the price and how to cancel are said plainly before anyone pays.
struct Paywall: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var choice = Store.yearly
    @State private var manage = false
    @State private var privacy = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label("Unlimited gems every day", systemImage: "sparkles")
                    Label("All kinds of places: beaches, castles, wineries and more", systemImage: "square.grid.2x2")
                    Label("Search up to 25 km away", systemImage: "scope")
                    Label("Save gems for later", systemImage: "bookmark")
                }
                if store.pro {
                    Section { Text("Cursive Pro is on. Thank you.") }
                } else if store.products.isEmpty {
                    Section { Text(store.problem ?? "Loading prices…").foregroundStyle(.secondary) }
                } else {
                    Section {
                        ForEach(store.products) { p in
                            Button { choice = p.id } label: {
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(p.displayName).font(.headline)
                                        Text(p.perPeriod)
                                    }
                                    Spacer()
                                    Image(systemName: choice == p.id ? "checkmark.circle.fill" : "circle")
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if let p = store.products.first(where: { $0.id == choice }) {
                        Section {
                            Button(store.trialAvailable && p.trial != nil ? "Start free trial" : "Subscribe for \(p.perPeriod)") { Task { await store.buy(p) } }
                                .bold().disabled(store.busy)
                        } footer: { Text(terms(p)) }
                    }
                }
                Section {
                    Button("Restore purchases") { Task { await store.restore() } }
                    Button("Manage subscription") { manage = true }
                    Link("Terms of Use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                    Button("Privacy") { privacy = true }
                }
                if let problem = store.problem, !store.products.isEmpty { Text(problem).foregroundStyle(.red) }
            }
            .navigationTitle("Cursive Pro")
            .toolbar { Button("Close") { dismiss() } }
            .manageSubscriptionsSheet(isPresented: $manage)
            .alert("Privacy", isPresented: $privacy) {} message: {
                Text("Cursive keeps your saved places and history on this phone. Your location is used on this phone to search Apple Maps and is not stored or sent anywhere else by Cursive.")
            }
        }
    }

    /// Apple guideline 3.1.2: what is charged, when, and how to stop it.
    private func terms(_ p: Product) -> String {
        let renew = "Cursive Pro renews automatically at \(p.perPeriod) until you cancel. Cancel any time in Settings > Apple Account > Subscriptions, at least 24 hours before the end of the current period. Payment is charged to your Apple Account."
        guard store.trialAvailable, let trial = p.trial else { return renew }
        return "Free for \(trial), then \(p.perPeriod). If you cancel at least 24 hours before the trial ends, you pay nothing. " + renew
    }
}
