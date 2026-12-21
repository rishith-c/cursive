import SwiftData
import SwiftUI

@main struct CursiveApp: App {
    @State private var store = Store()
    var body: some Scene {
        WindowGroup {
            Nearby().environment(store).task { await store.load() }
        }
        .modelContainer(for: Place.self)
    }
}
