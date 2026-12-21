import SwiftUI

/// The plan for one outing: the photo and its colours stay behind it.
struct PlanView: View {
    @Environment(Store.self) private var store
    var plan: Plan
    var finder: Finder
    @State private var invite = false
    @State private var go = false
    @State private var paywall = false
    @AppStorage("paywall after first plan") private var shownAfterFirst = false
    private let time = Date.FormatStyle(date: .omitted, time: .shortened)

    var body: some View {
        HeroPage(shot: plan.shot, title: plan.placeName, subtitle: plan.moment.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()), bar: "Your plan") {
            VStack(alignment: .leading, spacing: 0) {
                if let sky = plan.sky {
                    KitFact(icon: "cloud", title: "\(sky.chance.rawValue.capitalized) chance of being above the clouds", detail: sky.reason)
                    Divider().overlay(Kit.line)
                }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(plan.steps.enumerated()), id: \.offset) { i, step in
                        HStack(alignment: .top, spacing: 14) {
                            Text(step.time.formatted(time)).font(Kit.headline.monospacedDigit()).foregroundStyle(Kit.ink).frame(width: 64, alignment: .leading)
                            VStack(spacing: 0) {
                                Circle().fill(Kit.icon).frame(width: 7, height: 7).padding(.top, 7)
                                if i < plan.steps.count - 1 { Rectangle().fill(Kit.line).frame(width: 1).frame(maxHeight: .infinity) }
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(step.title).font(Kit.headline).foregroundStyle(Kit.ink)
                                Text(step.detail).font(Kit.small).foregroundStyle(Kit.muted)
                            }
                            .padding(.bottom, 16)
                        }
                    }
                }
                .padding(.vertical, 12)
                Divider().overlay(Kit.line)
                KitFact(icon: "backpack", title: "Bring along", detail: plan.bring.joined(separator: ", "))
                if let parking = plan.parking { KitFact(icon: "parkingsign", title: "Parking", detail: parking) }
                if let weather = plan.weather { KitFact(icon: "wind", title: "Weather then", detail: weather) }
                ForEach(plan.notes, id: \.self) { Text($0).font(Kit.small).foregroundStyle(Kit.muted).padding(.vertical, 4) }
                HStack(spacing: 12) {
                    KitButton(text: "Invite friends", icon: "person.2") { invite = true }
                    KitButton(text: "Go", icon: "location.north", style: .quiet) { go = true }
                }
                .padding(.top, 20)
            }
        }
        .navigationDestination(isPresented: $invite) { WhosIn(plan: plan) }
        .navigationDestination(isPresented: $go) { TrackingView(plan: plan) }
        .kitSheet(isPresented: $paywall) { Paywall() }
        .task {
            try? await Task.sleep(for: .seconds(1.2))
            if !store.pro, !shownAfterFirst { shownAfterFirst = true; paywall = true }
        }
    }
}

extension Plan {
    var gem: Gem { Gem(candidate: Candidate(id: placeID, name: placeName, kind: kind, metres: 0, latitude: lat, longitude: lon, ele: ele), shot: shot) }
    /// What goes in the message to friends. A join link comes with accounts.
    var message: String {
        let t = Date.FormatStyle(date: .omitted, time: .shortened)
        return "\(momentName) at \(placeName), \(moment.formatted(.dateTime.weekday(.wide).month().day())). "
            + (leave.map { "Leaving \($0.formatted(t)). " } ?? "") + "In or out? "
            + gem.mapsLink.absoluteString
    }
}
