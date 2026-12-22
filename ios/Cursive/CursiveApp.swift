import SwiftData
import SwiftUI

@main struct CursiveApp: App {
    @State private var store = Store()
    private let container: ModelContainer
    @State private var tracker: Tracker

    init() {
        // A store that cannot open stops the app, as before: going on without it would lose what is recorded next.
        var store: URL?
        #if DEBUG
        if OutingFixture.name != nil && !OutingFixture.real || Dump.places != nil { store = URL.temporaryDirectory.appending(path: "fixture-\(UUID().uuidString).store") }
        // A live fixture in the real store starts clean: an outing a failed test left unfinished would stand in its way.
        if OutingFixture.name != nil && OutingFixture.real { try? FileManager.default.removeItem(at: Tracker.file) }
        #endif
        let container = try! ModelContainer.cursive(at: store)
        self.container = container
        let tracker = Tracker(container.mainContext, file: store?.appendingPathExtension("outing") ?? Tracker.file, lockScreen: testing ? nil : LockScreen())
        #if DEBUG
        Dump.seed(.success(container))
        OutingFixture.apply(tracker)
        #endif
        _tracker = State(initialValue: tracker)
    }

    /// Under unit tests the app stays idle, so the tests own StoreKit and the network. Tests run Debug builds only.
    #if DEBUG
    private let testing = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    #else
    private let testing = false
    #endif
    private var fixture: AnyView? {
        #if DEBUG
        OutingFixture.name == nil ? nil : AnyView(OutingFixture.screen)
        #else
        nil
        #endif
    }
    var body: some SwiftUI.Scene {
        WindowGroup {
            if testing { Color.clear } else if let fixture { fixture.environment(store).environment(tracker).tint(Kit.ink) } else {
                // Reading tracking for every label not set through `kitType` (TOKENS.md: Inter −0.025 em).
                Root().environment(store).environment(tracker).tint(Kit.ink).tracking(TextStyle.text.size * TextStyle.text.tracking).task {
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
