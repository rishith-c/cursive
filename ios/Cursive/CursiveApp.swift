import SwiftData
import SwiftUI

@main struct CursiveApp: App {
    @State private var store = Store()
    /// Under unit tests the app stays idle, so the tests own StoreKit and the network.
    private let testing = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    var body: some SwiftUI.Scene {
        WindowGroup {
            if testing { Color.clear } else {
                // Reading tracking for every label not set through `kitType` (TOKENS.md: Inter −0.025 em).
                Root().environment(store).tint(Kit.ink).tracking(TextStyle.text.size * TextStyle.text.tracking).task {
                    #if DEBUG
                    await Dump.runIfAsked()
                    #endif
                    await store.load()
                }
            }
        }
        #if DEBUG
        .modelContainer(for: Place.self, inMemory: Dump.places != nil) { Dump.seed($0) }
        #else
        .modelContainer(for: Place.self)
        #endif
    }
}
