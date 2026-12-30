import Foundation
import SwiftData

/// Finds the best stretches of outings that have none yet: those from before Cursive looked for them, and all of them once more
/// when its rules change (`Bests.version`). Beside the main thread, a few at a time and with a rest in between, the newest first.
/// Whoever closes the app loses nothing: the next opening goes on with the rest.
enum OldBests {
    /// How many are looked through before they are kept. Every save makes the open pages count again.
    static let few = 10

    @concurrent static func find(_ box: ModelContainer, rest: Duration = .milliseconds(300)) async {
        let todo = waiting(box)
        for start in stride(from: 0, to: todo.count, by: few) {
            var found: [UUID: Data] = [:]
            for id in todo[start..<min(start + few, todo.count)] {
                if Task.isCancelled { return }
                autoreleasepool { found[id] = look(id, box) }
                try? await Task.sleep(for: rest / few)
            }
            keep(found, box)
            try? await Task.sleep(for: rest)
        }
    }

    private static func waiting(_ box: ModelContainer) -> [UUID] {
        ((try? ModelContext(box).fetch(Outings.newestFirst)) ?? []).filter { !Bests.kept($0.bestsData) }.map(\.id)
    }
    /// Read and let go at once: a recording is large, and its outing may be deleted while this works. One that cannot be read has
    /// no bests, and is not tried again.
    private static func look(_ id: UUID, _ box: ModelContainer) -> Data? {
        let context = ModelContext(box)
        guard let o = one(id, context) else { return nil }
        let place = o.placed ? Point(lat: o.latitude, lon: o.longitude) : nil
        return (o.run.map { Bests($0, to: place) } ?? Bests()).data
    }
    private static func keep(_ found: [UUID: Data], _ box: ModelContainer) {
        let context = ModelContext(box)
        context.autosaveEnabled = false
        for (id, data) in found { one(id, context)?.bestsData = data }
        try? context.save()
    }
    private static func one(_ id: UUID, _ context: ModelContext) -> Outing? {
        try? context.fetch(FetchDescriptor<Outing>(predicate: #Predicate { $0.id == id })).first
    }
}
