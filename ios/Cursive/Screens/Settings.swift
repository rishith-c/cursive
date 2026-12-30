import SwiftData
import SwiftUI

/// Who you are, then the lines in three groups: what you pay for and how it looks, recording, and what it tells you. All of it
/// is on one screen.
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
    private static var row: CGFloat { 44 }

    var body: some View {
        PaperPage(title: tr("Settings")) {
            Group {
                if let me = social.me { NavigationLink { ProfilePage() } label: { who(me.name, tr("Account and security")) } }
                else { Button { naming = true } label: { who(tr("Sign in")) } }
            }
            .padding(.top, -Spacing.x8).accessibilityIdentifier("accountRow")
            SignGroup {
                NavigationLink { MembershipPage() } label: { SignLine("ticket", tr("Membership"), value: store.plan?.name, tall: Self.row) }.accessibilityIdentifier("membershipRow")
                NavigationLink { ThemesPage() } label: { LooksLine(tall: Self.row) }.accessibilityElement(children: .combine).accessibilityIdentifier("themesRow")
            }
            .padding(.top, Spacing.x16)
            SignGroup {
                flip("speaker.wave.2", tr("Spoken cues"), $cues)
                flip("pause.circle", tr("Auto-pause"), $autoPause)
                NavigationLink { ConnectPage() } label: { SignLine(SignLine.health, tr("Apple Health"), tall: Self.row) }.accessibilityIdentifier("connectRow")
                NavigationLink { SiriPage() } label: { SignLine("waveform", "Siri", tall: Self.row) }.accessibilityIdentifier("siriRow")
            }
            .padding(.top, Spacing.x24)
            SignGroup {
                NavigationLink { AlertsPage() } label: { SignLine("bell", tr("Sky alerts"), tall: Self.row) }
                if Sound.any { flip("music.note", tr("Sounds"), $sounds) }
                NavigationLink { UnitsPage() } label: { SignLine("ruler", tr("Units"), value: Measuring.words, tall: Self.row) }.accessibilityIdentifier("unitsRow")
                NavigationLink { LanguagePage() } label: { SignLine("globe", tr("Language"), value: Tongue.name(TongueNow.shared.code), tall: Self.row) }.accessibilityIdentifier("languageRow")
                FaceIDRow(tall: Self.row)
            }
            .padding(.top, Spacing.x24)
            foot.padding(.top, Spacing.x16)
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

    /// Your face with the week round it, and your name.
    private func who(_ name: String, _ under: String? = nil) -> some View {
        HStack(spacing: Spacing.x16) {
            Tallied { t in FaceRings(days: t.week.ring, size: 64) { OwnAvatar(size: $0) } }.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Whole(name).kitType(.heading, 700)
                if let under { Whole(under).kitType(.secondary).foregroundStyle(Kit.soft) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading).contentShape(.rect).accessibilityElement(children: .combine)
    }
    /// The small print, in one line where it fits.
    private var foot: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.x24) { links }
                VStack(alignment: .leading, spacing: 0) { links }
            }
            #if DEBUG
            small(tr("Test build: start again from the first screen")) { Task { await store.startAgain() } }
            #endif
        }
    }
    @ViewBuilder private var links: some View {
        small(tr("Privacy")) { privacy = true }
        small(tr("Terms")) { terms = true }
        NavigationLink { AboutPage() } label: { print(tr("About")) }
    }
    private func small(_ name: String, _ action: @escaping () -> Void) -> some View { Button(action: action) { print(name) } }
    private func print(_ name: String) -> some View { Text(name).kitType(.secondary).foregroundStyle(Kit.soft).frame(minWidth: 44, minHeight: 44, alignment: .leading).contentShape(.rect) }
    private func flip(_ icon: String, _ name: String, _ on: Binding<Bool>) -> some View { Toggle(isOn: on) { SignLine(icon, name, end: .none, tall: Self.row) }.toggleStyle(KitSwitch()) }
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
