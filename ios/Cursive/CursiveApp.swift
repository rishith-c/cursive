import SwiftData
import SwiftUI

@main struct CursiveApp: App {
    @State private var store = Store()
    /// Under unit tests the app stays idle, so the tests own StoreKit and the network.
    private let testing = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    var body: some SwiftUI.Scene {
        WindowGroup {
            if testing { Color.clear } else {
                Discover().environment(store).tint(Kit.ink).task {
                    #if DEBUG
                    await Dump.runIfAsked()
                    #endif
                    await store.load()
                }
            }
        }
        .modelContainer(for: Place.self)
    }
}
