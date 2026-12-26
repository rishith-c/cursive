import SwiftUI

/// Whether the app waits for an account. One place to loosen it, should App Review ask.
@MainActor enum Gate {
    static let needed: Bool = {
        #if DEBUG
        // UI tests start the app with switches and no account; -account asks for the door all the same.
        // -doorless is kept for the next start without switches: iOS opens the app itself from a message or the Lock Screen.
        let args = Dump.args.dropFirst(), key = "doorless"
        if args.contains("-doorless") { UserDefaults.standard.set(true, forKey: key); return false }
        if args.contains(where: { $0.hasPrefix("-") && !$0.hasPrefix("-NS") }) { UserDefaults.standard.removeObject(forKey: key) }
        else if UserDefaults.standard.bool(forKey: key) { return false }
        return args.contains("-account") || !args.contains { $0.hasPrefix("-") && !$0.hasPrefix("-NS") }
        #else
        return true
        #endif
    }()
}

extension EnvironmentValues {
    /// At the door, where the whole app waits: the words stand at the foot of the screen and nothing closes.
    @Entry var door = false
}

/// Where the words begin, in points from the top of the screen; the cloud comes up to them.
private struct WordsTop: PreferenceKey {
    static var defaultValue: CGFloat { .infinity }
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = min(value, nextValue()) }
}

/// The way in, on the first run's own mountain above the cloud.
struct Door: View {
    @State private var mountain = Mountain(Mountain.first)
    @State private var words = 520.0
    @State private var height = 874.0
    private var top: Double { max(0.08, words / max(1, height)) }
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        ZStack {
            FirstLand(mountain: mountain, photo: nil, minute: 30, cloud: min(1.25, max(0.3, (1.30 - top) / 1.35)), under: 0, turn: 0.22)
                .animation(still ? nil : .easeInOut(duration: 0.6), value: top)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }.ignoresSafeArea()
            Introduction().environment(\.door, true).onPreferenceChange(WordsTop.self) { [$words] y in if y.isFinite { $words.wrappedValue = y } }
        }
        .background(Kit.paper).task { await mountain.load() }
    }
}

/// The words of a sign-in step: from the top in a sheet, at the foot of the screen at the door.
struct Standing<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.door) private var door
    var body: some View {
        GeometryReader { g in
            ScrollView {
                content.frame(maxWidth: .infinity, alignment: .leading)
                    .background { GeometryReader { Color.clear.preference(key: WordsTop.self, value: $0.frame(in: .global).minY) } }
                    .padding(Kit.margin).padding(.top, Spacing.x16)
                    .frame(minHeight: door ? g.size.height : 0, alignment: .bottom)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}
