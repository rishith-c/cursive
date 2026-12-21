import SwiftData
import SwiftUI

@main struct CursiveApp: App {
    @State private var store = Store()
    private let container: ModelContainer
    @State private var tracker: Tracker

    init() {
        // A store that cannot open stops the app, as before: going on without it would lose what is recorded next.
        let container = try! ModelContainer.cursive()
        self.container = container
        _tracker = State(initialValue: Tracker(container.mainContext))
    }

    /// Under unit tests the app stays idle, so the tests own StoreKit and the network.
    private let testing = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    var body: some SwiftUI.Scene {
        WindowGroup {
            if testing { Color.clear } else {
                // Reading tracking for every label not set through `kitType` (TOKENS.md: Inter −0.025 em).
                Root().modifier(KeepsRecording()).environment(store).environment(tracker).tint(Kit.ink).tracking(TextStyle.text.size * TextStyle.text.tracking).task {
                    #if DEBUG
                    await Dump.runIfAsked()
                    #endif
                    await tracker.writeToHealth()
                    await store.load()
                }
            }
        }
        .modelContainer(container)
    }
}
