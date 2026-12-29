import HealthKit
import SwiftUI
import WatchKit

@main struct CursiveWatchApp: App {
    @WKApplicationDelegateAdaptor(Hand.self) private var hand
    var body: some Scene { WindowGroup { WristRoot(run: hand.run) } }
}

/// The system wakes the watch app here: for an outing begun on the phone, after a crash, and when the phone has sent something.
@MainActor final class Hand: NSObject, WKApplicationDelegate {
    let run = WristRun(ShelfStore())

    func applicationDidFinishLaunching() { run.wake() }
    func handleActiveWorkoutRecovery() { run.wake(crashed: true) }
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) { run.join(workoutConfiguration) }
    func handle(_ backgroundTasks: Set<WKRefreshBackgroundTask>) {
        for task in backgroundTasks {
            if task is WKWatchConnectivityRefreshBackgroundTask { run.shelves.finish(task) } else { task.setTaskCompletedWithSnapshot(false) }
        }
    }
}

struct WristRoot: View {
    @Bindable var run: WristRun
    var body: some View {
        NavigationStack {
            switch run.step {
            case .ready: if run.shelves.shelf.member { WristStart(run: run) } else { WristClosed() }
            case .starting: WristStarting(run: run)
            case .live, .paused: WristLive(run: run)
            case .finishing, .finished: WristDone(run: run)
            }
        }
        .tint(Wrist.sea)
        .alert(Text(verbatim: "Cursive"), isPresented: Binding { run.problem != nil } set: { if !$0 { run.problem = nil } }) {
            Button(tr("Done")) { run.problem = nil }
        } message: { Text(verbatim: run.problem ?? "") }
        // Another language: every text is made again.
        .id(run.shelves.tongue)
        .environment(\.locale, Tongue.locale)
        .environment(\.layoutDirection, Tongue.rightToLeft ? .rightToLeft : .leftToRight)
    }
}
