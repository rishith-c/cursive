import SwiftData
import SwiftUI

/// Who you are, then the lines in groups: paying and the account, recording, what it tells you and how it looks, the small
/// print.
struct SettingsPage: View {
    @Environment(Social.self) private var social
    @Environment(Store.self) private var store
    @AppStorage("sounds") private var sounds = true
    /// Read by the recorder.
    @AppStorage("autoPause") private var autoPause = true
    @AppStorage(Voice.key) private var cues = true
    @State private var terms = false
    @State private var privacy = false
    @State private var naming = false
    #if DEBUG
    @State private var connecting = false
    #endif

    var body: some View {
        PaperPage(title: tr("Settings")) {
            Group {
                if let me = social.me { NavigationLink { ProfilePage() } label: { who(Avatar(me, size: 64), me.name) } }
                else { Button { naming = true } label: { who(SkySign(icon: "person", fill: .blue, size: 64), tr("Sign in")) } }
            }
            // All of it on one screen.
            .padding(.top, -Spacing.x8)
            SignGroup {
                NavigationLink { MembershipPage() } label: { SignLine("ticket", tr("Membership")) }.accessibilityIdentifier("membershipRow")
                if social.signedIn { NavigationLink { SecurityPage() } label: { SignLine("lock", tr("Account and security")) } }
            }
            .padding(.top, Spacing.x16)
            SignGroup {
                flip("speaker.wave.2", tr("Spoken cues"), $cues)
                flip("pause.circle", tr("Auto-pause"), $autoPause)
                NavigationLink { ConnectPage() } label: { SignLine(SignLine.health, tr("Apple Health")) }.accessibilityIdentifier("connectRow")
                NavigationLink { SiriPage() } label: { SignLine("waveform", "Siri") }.accessibilityIdentifier("siriRow")
            }
            .padding(.top, Spacing.x16)
            SignGroup {
                NavigationLink { AlertsPage() } label: { SignLine("bell", tr("Sky alerts")) }
                NavigationLink { ThemesPage() } label: { LooksLine() }.accessibilityElement(children: .combine).accessibilityIdentifier("themesRow")
                NavigationLink { LanguagePage() } label: { SignLine("globe", tr("Language")) }.accessibilityIdentifier("languageRow")
                NavigationLink { UnitsPage() } label: { SignLine("ruler", tr("Units"), value: Measuring.words) }.accessibilityIdentifier("unitsRow")
                if Sound.any { flip("waveform", tr("Sounds"), $sounds) }
            }
            .padding(.top, Spacing.x16)
            SignGroup {
                Button { privacy = true } label: { SignLine("checkmark.shield", tr("Privacy")) }
                Button { terms = true } label: { SignLine("doc.text", tr("Terms")) }
                NavigationLink { AboutPage() } label: { SignLine("info.circle", tr("About")) }
                #if DEBUG
                Button { Task { await store.startAgain() } } label: { SignLine("arrow.counterclockwise", tr("Test build: start again from the first screen"), end: .none) }
                #endif
            }
            .padding(.top, Spacing.x16)
        }
        .kitSheet(isPresented: $privacy) { WordsPage(page: .privacy) }
        .kitSheet(isPresented: $terms) { WordsPage(page: .terms) }
        .kitSheet(isPresented: $naming) { Introduction() }
        #if DEBUG
        // -screen connect: that page at once, to look at it.
        .navigationDestination(isPresented: $connecting) { ConnectPage() }
        .task { if Dump.screen == "connect" { try? await Task.sleep(for: .seconds(1)); connecting = true } }
        // -sheet signin, privacy or terms: opens it, to look at it.
        .task {
            guard let word = UserDefaults.standard.string(forKey: "sheet") else { return }
            try? await Task.sleep(for: .seconds(1))
            switch word { case "privacy": privacy = true; case "terms": terms = true; default: naming = true }
        }
        #endif
    }
    private func who(_ face: some View, _ name: String) -> some View {
        HStack(spacing: Spacing.x16) {
            face
            VStack(alignment: .leading, spacing: 0) {
                Whole(name).kitType(.heading, 750).fixedSize(horizontal: false, vertical: true)
                if store.pro { Text(tr("Member")).kitType(.secondary, 500).foregroundStyle(Kit.soft) }
            }
            Spacer(minLength: 0)
        }
        .multilineTextAlignment(.leading).contentShape(.rect).accessibilityElement(children: .combine)
    }
    private func flip(_ icon: String, _ name: String, _ on: Binding<Bool>) -> some View { Toggle(isOn: on) { SignLine(icon, name, end: .none) }.toggleStyle(KitSwitch()) }
}

/// Lines that belong together, with a hairline between them from the words on.
struct SignGroup<Lines: View>: View {
    @ViewBuilder var lines: Lines
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group(subviews: lines) { all in
                ForEach(all) { line in
                    if line.id != all.first?.id { HStack(spacing: Spacing.x12) { Color.clear.frame(width: 28, height: 1); Hairline() } }
                    line
                }
            }
        }
    }
}

/// A line of a page: its sign, its words, what it is set to, and where it leads. As `SignRow`, but as low as a finger
/// allows, so that all of a page is seen at once.
struct SignLine: View {
    enum End { case further, outside, none }
    var icon: String, text: String
    /// A word more under it.
    var under: String?
    var value: String?
    var end = End.further
    var tall: CGFloat = 48
    @Environment(\.dynamicTypeSize) private var type
    /// Not a sign of the system: Apple's own icon of Health.
    static let health = "health"
    init(_ icon: String, _ text: String, under: String? = nil, value: String? = nil, end: End = .further, tall: CGFloat = 48) {
        self.icon = icon; self.text = text; self.under = under; self.value = value; self.end = end; self.tall = tall
    }
    var body: some View {
        HStack(spacing: Spacing.x12) {
            // The mountains are drawn twice as wide as any other sign.
            if icon == Self.health { HealthIcon(size: 28) }
            else { Image(systemName: icon).font(.system(size: icon == "mountain.2" ? 15 : 19, weight: .regular)).frame(width: 28).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: 0) {
                Whole(text).kitType(.text, 550)
                if let under { Whole(under).kitType(.fine).foregroundStyle(Kit.muted) }
                // Beside the name there is no room for it at the largest text.
                if let value, type.isAccessibilitySize { Whole(value).kitType(.secondary).foregroundStyle(Kit.muted) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Spacing.x8)
            if let value, !type.isAccessibilitySize { Text(value).kitType(.secondary).foregroundStyle(Kit.muted) }
            if end != .none { Image(systemName: end == .further ? "chevron.forward" : "arrow.up.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true) }
        }
        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).padding(.vertical, under == nil ? 0 : Spacing.x8).frame(maxWidth: .infinity, minHeight: tall, alignment: .leading).contentShape([.interaction, .accessibility], .rect)
    }
}

/// The saved places watched for a good sky, a switch each.
struct AlertsPage: SamePage {
    nonisolated static func == (a: Self, b: Self) -> Bool { true }
    @Query(filter: #Predicate<Place> { $0.saved }, sort: \Place.savedAt, order: .reverse) private var saved: [Place]
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        PaperPage(title: tr("Sky alerts"), under: saved.isEmpty ? nil : tr("The evening before, if it looks good")) {
            if saved.isEmpty {
                NothingYet(icon: "bell", words: tr("Save a place to be told about its sky"), way: .home)
            }
            ForEach(saved) { p in
                HStack(spacing: Spacing.x16) {
                    if !type.isAccessibilitySize { Scenery(gem: p.gem, side: 120).frame(width: 64, height: 56).clipShape(RoundedRectangle(cornerRadius: Kit.radiusSmall, style: .continuous)).accessibilityHidden(true) }
                    SkySwitch(gem: p.gem, listed: true)
                }
                .padding(.vertical, Spacing.x8)
            }
        }
    }
}
