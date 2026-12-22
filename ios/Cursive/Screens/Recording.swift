import SwiftUI

/// Around the whole app: the way back to an outing being recorded after its screen was left, and the offer to resume or
/// save one the app was closed in the middle of. Plain text until these have a design.
struct KeepsRecording: ViewModifier {
    @Environment(Tracker.self) private var tracker
    @Environment(\.goHome) private var goHome
    @State private var open: Plan?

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
            // A tap on the Lock Screen card.
            .onOpenURL { _ in if let live = tracker.live, !tracker.watched { open = live.plan } }
            .onChange(of: tracker.resumed?.id) { if let plan = tracker.resumed { tracker.resumed = nil; if !tracker.watched { open = plan } } }
            .alert("Unfinished outing", isPresented: .constant(tracker.unfinished != nil && !tracker.resumeWhenOpen), presenting: tracker.unfinished) { _ in
                Button("Resume") { tracker.resumeUnfinished(); open = tracker.live?.plan }
                Button("Save") { tracker.saveUnfinished() }
            } message: { u in
                let run = u.run
                Text("\(u.plan.placeName), \(Tracker.units.distance(run.metres)) \(Tracker.units.short), started \(run.start.formatted(date: .abbreviated, time: .shortened)). Cursive closed before you finished it.")
            }
    }
}
