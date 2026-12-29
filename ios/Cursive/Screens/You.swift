import SwiftData
import SwiftUI

/// The You tab (A21): the week, then Saved, Your book, Settings and Go Pro as rows.
struct YouHome: View {
    var finder: Finder
    @Binding var tab: Tab
    @Query(filter: #Predicate<Place> { $0.saved }, sort: \Place.savedAt, order: .reverse) private var saved: [Place]
    @Query(filter: #Predicate<Place> { $0.lastVisit != nil }, sort: \Place.lastVisit, order: .reverse) private var visited: [Place]
    @Environment(Store.self) private var store
    @Environment(Social.self) private var social
    @State private var paywall = false
    /// The book opens by itself for a stamp just earned.
    @State private var book = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("You").kitTitle().foregroundStyle(Kit.ink).padding(.bottom, Spacing.x12)
                    if let me = social.me {
                        NavigationLink { ProfilePage(finder: finder) } label: {
                            HStack(spacing: Spacing.x16) {
                                Avatar(me, size: 64)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(me.name).kitType(.heading).foregroundStyle(Kit.ink)
                                    Text("@\(me.handle)").kitType(.secondary).foregroundStyle(Kit.muted)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: "chevron.right").font(Kit.inter(15, 500)).foregroundStyle(Kit.ink).accessibilityHidden(true)
                            }
                            .multilineTextAlignment(.leading).contentShape([.interaction, .accessibility], .rect)
                        }
                        .accessibilityElement(children: .combine).accessibilityIdentifier("profile").padding(.bottom, Spacing.x24)
                    }
                    WeekCard().padding(.bottom, Spacing.x8)
                    NavigationLink { BestMorningsPage(finder: finder) } label: { YouRow("Best mornings") }
                    NavigationLink { FriendsPage() } label: { YouRow("Friends", detail: social.asking.isEmpty ? nil : social.asking.count == 1 ? "\(social.asking[0].from?.name ?? "Someone") asked to be friends" : "\(social.asking.count) people asked to be friends") }
                    NavigationLink { Saved(finder: finder) } label: { YouRow("Saved", photos: saved) }
                    NavigationLink { BookPage(finder: finder) } label: { YouRow("Your book", stamps: visited) }
                    NavigationLink { SettingsPage() } label: { YouRow("Settings") }
                    NavigationLink { AboutPage() } label: { YouRow("About") }
                    Button { paywall = true } label: { YouRow(store.pro ? "Cursive Pro" : "Go Pro") }
                }
                .buttonStyle(Pressed())
                .padding(Spacing.margin)
            }
            .fadesUnderClock()
            .fadesUnderBar()
            .background(Kit.paper)
            .kitSheet(isPresented: $paywall) { Paywall(shot: saved.first?.gem.shot ?? visited.first?.gem.shot) }
            .toolbarVisibility(.hidden, for: .navigationBar)
            .floatingBar(fade: Spacing.x32) { TabBar(tab: $tab) }
            .navigationDestination(isPresented: $book) { BookPage(finder: finder) }
            .onAppear { if BookDoor.arriving != nil { book = true } }
        }
    }
}

/// A row with a hairline under it, a chevron, and up to two places' own round photos (never a terrain picture), or three of their stamps.
struct YouRow: View {
    var title: String
    var detail: String?
    var photos: [Place]
    var stamps: [Place]
    init(_ title: String, detail: String? = nil, photos: [Place] = [], stamps: [Place] = []) { self.title = title; self.detail = detail; self.photos = photos; self.stamps = stamps }

    var body: some View {
        HStack(spacing: Spacing.x12) {
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Text(title).kitType(.text, detail == nil ? 400 : 550).foregroundStyle(Kit.ink)
                if let detail { Text(detail).kitType(.secondary).foregroundStyle(Kit.muted) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: -Spacing.x8) {
                ForEach(photos.filter { $0.gem.shot.map { $0.source != .terrain } ?? false }.prefix(2)) { p in
                    Photo(shot: p.gem.shot).frame(width: 36, height: 36).clipShape(.circle)
                }
            }
            .accessibilityHidden(true)
            HStack(spacing: -Spacing.x12) {
                ForEach(Array(stamps.filter { $0.gem.shot != nil }.prefix(3).enumerated()), id: \.element.id) { i, p in
                    Stamp(shot: p.gem.shot, date: p.lastVisit ?? .now).frame(width: 38, height: 38 / StampMath.ratio).rotationEffect(.degrees([-6, 3, 8][i])).zIndex(Double(-i))
                }
            }
            .accessibilityHidden(true)
            Image(systemName: "chevron.right").font(Kit.inter(15, 500)).foregroundStyle(Kit.ink).accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, Spacing.x8).frame(minHeight: 66).contentShape([.interaction, .accessibility], .rect)
        .overlay(alignment: .bottom) { Hairline() }
    }
}

struct Hairline: View { var body: some View { Rectangle().fill(Kit.line).frame(height: 1).accessibilityHidden(true) } }

/// The places you saved, as photo tiles.
struct Saved: View {
    @Query(filter: #Predicate<Place> { $0.saved }, sort: \Place.savedAt, order: .reverse) private var saved: [Place]
    var finder: Finder

    var body: some View {
        HeroPage(title: "Saved") {
            if saved.isEmpty { Text("Places you save appear here.").kitType(.text).foregroundStyle(Kit.muted) }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: Spacing.x12), GridItem(.flexible())], spacing: Spacing.x12) {
                ForEach(saved.filter { $0.gem.shot != nil }) { p in
                    link(p) { KitCard(shot: p.gem.shot, title: p.name, subtitle: p.gem.kind.noun.capitalized, height: 220, titleSize: 24) }
                }
            }
            // As on Discover, a place without a photo is a plain row.
            if saved.contains(where: { $0.gem.shot == nil }) {
                VStack(spacing: 0) {
                    ForEach(saved.filter { $0.gem.shot == nil }) { p in link(p) { YouRow(p.name, detail: p.gem.kind.noun.capitalized) } }
                }
            }
            if !saved.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Tell me when the sky is good").kitType(.heading).foregroundStyle(Kit.ink)
                    Text("A message the evening before, with when to leave.").kitType(.secondary).foregroundStyle(Kit.muted).padding(.vertical, Spacing.x8)
                    ForEach(saved) { p in SkySwitch(gem: p.gem, listed: true).overlay(alignment: .bottom) { Hairline() } }
                }
            }
        }
    }

    private func link(_ p: Place, @ViewBuilder label: () -> some View) -> some View {
        NavigationLink { PlaceView(gem: p.gem, sky: nil, finder: finder) } label: { label() }.buttonStyle(.plain)
    }
}

/// Terrain style, what happens on a walk, and the purchase and privacy links. Styles other than Sage are Pro.
struct SettingsPage: View {
    @Environment(Store.self) private var store
    @AppStorage("skin") private var skin = Skin.sage.rawValue
    @AppStorage("sounds") private var sounds = true
    /// Read by the recorder.
    @AppStorage("autoPause") private var autoPause = true
    @Environment(Social.self) private var social
    @State private var terms = false
    @State private var paywall = false
    @State private var privacy = false

    var body: some View {
        HeroPage(title: "Settings") {
            VStack(alignment: .leading, spacing: 0) {
                Toggle("Sounds", isOn: $sounds).toggleStyle(KitSwitch()).frame(minHeight: Spacing.rowHeight)
                Text("Quiet clicks on the sun path and buttons. The mute switch silences them too.").kitType(.secondary).foregroundStyle(Kit.muted)
                Toggle("Pause when standing still", isOn: $autoPause).toggleStyle(KitSwitch()).frame(minHeight: Spacing.rowHeight).padding(.top, Spacing.x8)
                Text("Terrain style").kitType(.heading).padding(.top, Spacing.section).padding(.bottom, Spacing.x8)
                ForEach(Skin.allCases.filter { $0 != .navy }) { s in
                    let locked = s.pro && !store.pro, on = Skin.current(pro: store.pro) == s
                    row(s.name, icon: locked ? "lock" : on ? "checkmark" : nil) { if locked { paywall = true } else { skin = s.rawValue; Haptics.play(.click) } }
                        .accessibilityValue(locked ? "Pro" : "").accessibilityAddTraits(on ? .isSelected : [])
                }
                Text("Purchases and privacy").kitType(.heading).padding(.top, Spacing.section).padding(.bottom, Spacing.x8)
                row("Restore purchases") { Task { await store.restore() } }
                if let problem = store.problem { Text(problem).kitType(.secondary).padding(.vertical, Spacing.x8) }
                row("Privacy") { privacy = true }
                row("Terms") { terms = true }
                if social.signedIn { NavigationLink { SecurityPage() } label: { SettingRow("Account and security", icon: "chevron.right") }.buttonStyle(Pressed()) }
            }
            .kitType(.text).foregroundStyle(Kit.ink)
        }
        .task { store.problem = nil }
        .kitSheet(isPresented: $paywall) { Paywall(shot: nil) }
        .kitSheet(isPresented: $privacy) { WordsPage(page: .privacy) }
        .kitSheet(isPresented: $terms) { WordsPage(page: .terms) }
    }

    private func row(_ title: String, icon: String? = nil, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).kitType(.text)
                Spacer(minLength: Spacing.x12)
                if let icon { Image(systemName: icon).font(Kit.inter(15, 500)).accessibilityHidden(true) }
            }
            .frame(minHeight: Spacing.rowHeight).contentShape([.interaction, .accessibility], .rect)
            .overlay(alignment: .bottom) { Hairline() }
        }
        .buttonStyle(Pressed())
    }
}
