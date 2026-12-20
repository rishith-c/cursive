import SwiftUI

@main struct CursiveApp: App {
    @State private var app = AppModel()
    var body: some SwiftUI.Scene {
        WindowGroup { Root(app: app).persistentSystemOverlays(.automatic) }
    }
}

/// One screen at a time over the one ball. Each new one opens out of it.
struct Root: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var phase
    var app: AppModel
    var body: some View {
        ZStack {
            BallView(calm: app.live != nil)
            ZStack { screen }.frame(maxWidth: .infinity, maxHeight: .infinity).id(app.screen.id).transition(still ? .identity : .opening).zIndex(Double(app.turns + 1))      // always over the ball
        }
        .ignoresSafeArea()
        .task(id: phase) { if phase == .active { await app.refresh() } }
    }
    @ViewBuilder private var screen: some View {
        switch app.screen {
        case .onboarding: TakeView(app: app, talking: false)
        case .talk(let held): TakeView(app: app, talking: true, held: held)
        case .ask: AskView(app: app)
        case .plan: PlanView(app: app)
        case .live: if let live = app.live { LiveView(app: app, live: live) }
        case .summary(let run, let demo): SummaryView(app: app, run: run, demo: demo)
        case .settings: SettingsView(app: app)
        }
    }
}
