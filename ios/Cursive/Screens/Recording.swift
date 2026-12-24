import SwiftUI

/// Around the whole app: the way back to an outing being recorded after its screen was left, and the offer to resume or
/// save one the app was closed in the middle of. Plain text until these have a design.
struct KeepsRecording: ViewModifier {
    @Environment(Tracker.self) private var tracker
    @Environment(\.goHome) private var goHome
    @Environment(SkyAlerts.self) private var alerts
    @State private var open: Plan?
    /// A tapped sky message.
    @State private var message: SkyAlert?

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            if let live = tracker.live, !tracker.watched {
                Button { open = live.plan } label: {
                    Text("Recording \(live.name). Open").kitType(.secondary).foregroundStyle(Kit.ink).lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.plain).background(Kit.paper, ignoresSafeAreaEdges: .top).accessibilityIdentifier("recording")
            }
            content
        }
            .fullScreenCover(item: $open) { plan in
                NavigationStack { TrackingView(plan: plan) }.environment(\.goHome) { open = nil; goHome($0) }
            }
            .fullScreenCover(item: $message) { m in
                NavigationStack { SkyMessage(alert: m) }.environment(\.goHome) { message = nil; goHome($0) }
            }
            // Also when the tap started the app. Whatever page or sheet was open closes first, so nothing holds it back.
            .task(id: alerts.tapped?.id) {
                guard let m = alerts.tapped else { return }
                if !m.weekend, TripWatch.plan(of: m.id) == nil, let plan = m.picks.first?.plan { PlanStore.save(plan) }
                message = nil; goHome(.plans); message = m; alerts.tapped = nil
            }
            // A tap on the Lock Screen card.
            .onOpenURL { url in if url.host() != "join", let live = tracker.live, !tracker.watched { open = live.plan } }
            .onChange(of: tracker.resumed?.id, initial: true) { if let plan = tracker.resumed { tracker.resumed = nil; if !tracker.watched { open = plan } } }
            .alert("Unfinished outing", isPresented: .constant(tracker.unfinished != nil && !tracker.resumeWhenOpen), presenting: tracker.unfinished) { _ in
                Button("Resume") { tracker.resumeUnfinished(); open = tracker.live?.plan }
                Button("Save") { tracker.saveUnfinished() }
            } message: { u in
                let run = u.run
                Text("\(u.plan.placeName), \(Tracker.units.distance(run.metres)) \(Tracker.units.short), started \(run.start.formatted(date: .abbreviated, time: .shortened)). Cursive closed before you finished it.")
            }
    }
}
