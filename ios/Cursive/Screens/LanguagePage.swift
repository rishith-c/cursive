import SwiftUI

/// The language chosen, for the screens: everything is made again in it.
@MainActor @Observable final class TongueNow {
    static let shared = TongueNow()
    private(set) var code = Tongue.code
    func choose(_ new: String) { guard new != code else { return }; Tongue.choose(new); code = new }
}

/// The app in the language chosen. Before anything else, once, it asks for it.
struct InTongue<Content: View>: View {
    @ViewBuilder var content: Content
    @AppStorage("languageChosen") private var chosen = false
    /// Answered in this start of the app.
    @State private var said = false
    private let now = TongueNow.shared
    @Environment(Tracker.self) private var tracker
    @Environment(Social.self) private var social
    private var due: Bool {
        #if DEBUG
        // UI tests start where they always did; -language shows it to them.
        if Dump.args.contains("-language") { return !said }
        guard Dump.byHand else { return false }
        #endif
        // Never in the way of an outing that is being recorded, or one that waits to be saved.
        return !chosen && tracker.live == nil && tracker.unfinished == nil
    }
    var body: some View {
        ZStack {
            if due {
                ChooseLanguage { withAnimation(.easeInOut(duration: 0.35)) { chosen = true; said = true } }.transition(.opacity)
                    // An invitation tapped before the first start opens right after it.
                    .onOpenURL { url in if url.host() == "join", let code = Social.code(in: url.path()) { social.code = code } }
            } else { content.id(now.code).transition(.opacity) }
        }
        .modifier(Spoken(code: now.code))
        .modifier(OpensFriends())
    }
}

/// Dates, direction and letter shapes of a language, for everything inside.
struct Spoken: ViewModifier {
    var code: String
    func body(content: Content) -> some View {
        content.environment(\.locale, Tongue.locale).environment(\.layoutDirection, Tongue.rightToLeft ? .rightToLeft : .leftToRight)
            .typesettingLanguage(Locale.Language(identifier: code))
    }
}

/// The very first page: "Choose your language", over the mountain the next page opens on. A tap turns the whole page into
/// that language.
struct ChooseLanguage: View {
    var done: () -> Void
    private let now = TongueNow.shared
    @State private var first = Mountain(Mountain.first)
    @State private var dawn = false
    /// Where the words begin, as a part of the screen: the land has gone into paper there.
    private static let words = 0.36
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        // At the largest text the words need the room of the picture.
        let words = type.isAccessibilitySize ? 0.12 : Self.words
        // Read here, so that the title and the button too are made again in the language that is tapped.
        let code = now.code
        GeometryReader { g in
            let whole = g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom
            VStack(alignment: .leading, spacing: 0) {
                PageTitle(tr("Choose your language")).lineHeight(.title).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x8)
                ScrollViewReader { page in
                    ScrollView {
                        Languages(chosen: code) { new in Haptics.play(.tick); withAnimation(still ? nil : .easeOut(duration: 0.2)) { now.choose(new) } }
                            .padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x32)
                    }
                    .scrollIndicators(.hidden)
                    // The last row goes into the paper over the button.
                    .mask { VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x32) } }
                    .onAppear { page.scrollTo(code, anchor: .center) }
                }
                KitButton(text: tr("Continue"), action: done).padding(.horizontal, Kit.margin).padding(.top, Spacing.x8).padding(.bottom, Spacing.x12)
            }
            .padding(.top, max(0, whole * words - g.safeAreaInsets.top))
        }
        .background { FirstLand(mountain: first, minute: dawn ? 30 : -4, turn: 0.22, lift: 1, words: words).animation(still ? nil : .easeOut(duration: 1.6), value: dawn).ignoresSafeArea() }
        .background(Kit.paper.ignoresSafeArea())
        .task { await first.load(); dawn = true }
        .accessibilityElement(children: .contain).accessibilityIdentifier("language")
    }
}

/// Every language iOS has, each by its own name: the ones this phone is set to first.
struct Languages: View {
    var chosen: String
    var pick: (String) -> Void
    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(Self.inOrder, id: \.self) { code in
                let on = code == chosen
                Button { pick(code) } label: {
                    HStack(spacing: Spacing.x12) {
                        Text(Tongue.name(code)).kitType(.text, on ? 700 : 500).foregroundStyle(on ? Kit.accent : Kit.ink).typesettingLanguage(Locale.Language(identifier: code))
                        Spacer(minLength: 0)
                        if on { Image(systemName: "checkmark").font(.system(size: 17, weight: .semibold)).foregroundStyle(Kit.accent) }
                    }
                    .multilineTextAlignment(.leading).padding(.vertical, Spacing.x12).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .overlay(alignment: .bottom) { Rectangle().fill(Kit.line).frame(height: 1) }.contentShape(.rect)
                }
                .buttonStyle(Pressed()).id(code).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("language.\(code)")
            }
        }
    }
    static let inOrder: [String] = {
        var mine: [String] = []
        for p in Locale.preferredLanguages {
            if let c = Bundle.preferredLocalizations(from: Tongue.all, forPreferences: [p]).first, !mine.contains(c), Locale(identifier: c).language.languageCode == Locale(identifier: p).language.languageCode { mine.append(c) }
        }
        if !mine.contains("en") { mine.append("en") }
        return mine + Tongue.all.filter { !mine.contains($0) }.sorted { Tongue.name($0).compare(Tongue.name($1), options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en")) == .orderedAscending }
    }()
}

/// The same choice in Settings.
struct LanguagePage: View {
    private let now = TongueNow.shared
    var body: some View { PaperPage(title: tr("Language")) { Languages(chosen: now.code) { code in Haptics.play(.tick); now.choose(code) } } }
}
