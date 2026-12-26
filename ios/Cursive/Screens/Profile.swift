import PhotosUI
import SwiftData
import SwiftUI

/// Someone's photo in a circle, or their two letters until it is here.
struct Avatar: View {
    @Environment(Social.self) private var social
    var profile: Profile?, name: String, size: CGFloat = 40
    init(_ p: Profile, size: CGFloat = 40) { profile = p; name = p.name; self.size = size }
    init(_ m: Member, size: CGFloat = 40) { profile = m.profiles; name = m.name; self.size = size }
    var body: some View {
        Group {
            if let path = profile?.avatar_path, let face = social.faces[path] { Image(uiImage: face).resizable().scaledToFill().frame(width: size, height: size).clipShape(.circle) }
            else { Initials(name: name, size: size) }
        }
        .accessibilityHidden(true)
        .task(id: profile?.avatar_path) { if let path = profile?.avatar_path { await social.fetchFace(path) } }
    }
}

/// You, as your friends see you, and under it what only this phone knows.
struct ProfilePage: View {
    @Environment(Social.self) private var social
    var finder: Finder
    @Query(Outings.newestFirst) private var outings: [Outing]
    @Query(filter: #Predicate<Place> { $0.lastVisit != nil }, sort: \Place.lastVisit, order: .reverse) private var visited: [Place]
    @State private var editing = false

    var body: some View {
        HeroPage(title: "") {
            VStack(alignment: .leading, spacing: 0) {
                if let me = social.me {
                    HStack(alignment: .top) { Avatar(me, size: 112); Spacer(); KitButton(text: "Edit", style: .quiet) { editing = true }.accessibilityLabel("Edit profile") }.padding(.top, -Spacing.x48)
                    Text(me.name).kitTitle(40).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x16).accessibilityAddTraits(.isHeader)
                    Text(["@\(me.handle)", social.home].compactMap { $0 }.joined(separator: " · ")).kitType(.text).foregroundStyle(Kit.muted).padding(.top, Spacing.x4)
                    if let story { Text(story).kitType(.text).lineHeight(.text).foregroundStyle(Kit.ink).padding(.top, Spacing.x16).fixedSize(horizontal: false, vertical: true) }
                    Color.clear.frame(height: Spacing.x24)
                    let seen = visited.filter { $0.gem.shot.map { $0.source != .terrain } ?? false }.prefix(4)
                    if !seen.isEmpty {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: Spacing.x12), GridItem(.flexible())], spacing: Spacing.x12) {
                            ForEach(seen) { p in
                                NavigationLink { PlaceView(gem: p.gem, sky: nil, finder: finder) } label: { KitCard(shot: p.gem.shot, title: p.name, subtitle: p.gem.kind.noun.capitalized, height: 200, titleSize: 22) }.buttonStyle(.plain)
                            }
                        }
                        .padding(.bottom, Spacing.x16)
                    }
                    NavigationLink { FriendsPage() } label: { YouRow("Friends", detail: social.friends.isEmpty ? "None yet" : social.friends.prefix(3).map(\.name).formatted(.list(type: .and)) + (social.friends.count > 3 ? " and \(social.friends.count - 3) more" : "")) }
                    NavigationLink { SecurityPage() } label: { YouRow("Account and security") }
                }
            }
            .buttonStyle(Pressed())
        }
        .task { if let me = social.me { _ = await social.homeOf(me.id) } }
        .kitSheet(isPresented: $editing) { NamePage() }
    }

    /// "12 outings and 48.3 mi, to 7 places." Kept on this phone, never on the profile friends see.
    private var story: String? {
        guard !outings.isEmpty else { return nil }
        let metres = outings.reduce(0) { $0 + $1.metres }
        var s = outings.count == 1 ? "1 outing" : "\(outings.count) outings"
        if metres > 0 { s += " and \(Say.distance(metres))" }
        if !visited.isEmpty { s += ", to \(visited.count == 1 ? "1 place" : "\(visited.count) places")" }
        return s + ". Only you see this."
    }
}

/// A friend: who they are, the plans you share, and the ways out.
struct FriendPage: View {
    @Environment(Social.self) private var social
    @Environment(\.dismiss) private var dismiss
    var profile: Profile
    @State private var home: String?
    @State private var attempt = Try()
    @State private var asking: Ask?
    @State private var told = false
    private enum Ask: String, Identifiable { case remove, block, report; var id: String { rawValue } }

    var body: some View {
        let together = social.plans.filter { p in p.plan_members.contains { $0.user_id == profile.id && $0.rsvp != .no } }
        HeroPage(title: "") {
            VStack(alignment: .leading, spacing: 0) {
                Avatar(profile, size: 112).padding(.top, -Spacing.x48)
                Text(profile.name).kitTitle(40).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x16).accessibilityAddTraits(.isHeader)
                Text(["@\(profile.handle)", home].compactMap { $0 }.joined(separator: " · ")).kitType(.text).foregroundStyle(Kit.muted).padding(.top, Spacing.x4)
                if !together.isEmpty {
                    Text("Plans together").kitType(.heading).foregroundStyle(Kit.ink).padding(.top, Spacing.section).padding(.bottom, Spacing.x8).accessibilityAddTraits(.isHeader)
                    ForEach(together) { p in NavigationLink { ChatPage(plan: p) } label: { YouRow(p.details.placeName, detail: "\(p.details.momentName), \(Say.day(p.details.moment))") } }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Button { asking = .remove } label: { SettingRow("Remove friend") }
                    Button { asking = .report } label: { SettingRow("Report") }
                    Button { asking = .block } label: { SettingRow("Block") }
                }
                .padding(.top, Spacing.section)
                if let p = attempt.problem ?? (told ? "Thank you. Your report was sent." : nil) { Text(p).kitType(.secondary).foregroundStyle(Kit.ink).padding(.top, Spacing.x12) }
            }
            .buttonStyle(Pressed())
        }
        .onChange(of: told) { if told { AccessibilityNotification.Announcement("Your report was sent.").post() } }
        .task { home = await social.homeOf(profile.id) }
        .confirmationDialog(asking == .block ? "They will not find you, write to you or see your plans." : asking == .report ? "What is wrong?" : "You can ask each other again later.",
                            isPresented: Binding { asking != nil } set: { if !$0 { asking = nil } }, titleVisibility: .visible, presenting: asking) { a in
            switch a {
            case .remove: Button("Remove \(profile.name)", role: .destructive) { attempt { try await social.remove(profile); dismiss() } }
            case .block: Button("Block \(profile.name)", role: .destructive) { attempt { try await social.block(profile); dismiss() } }
            case .report: ForEach(["Their photo", "Their name", "How they behave", "They pretend to be someone else"], id: \.self) { why in
                Button(why) { attempt { try await social.report(person: profile, reason: why); told = true } } }
            }
        }
    }
}

/// One line that does something, with a hairline under it.
struct SettingRow: View {
    var title: String, detail: String?, icon: String?
    init(_ title: String, detail: String? = nil, icon: String? = nil) { self.title = title; self.detail = detail; self.icon = icon }
    var body: some View {
        HStack(spacing: Spacing.x12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).kitType(.text).foregroundStyle(Kit.ink)
                if let detail { Text(detail).kitType(.secondary).foregroundStyle(Kit.muted) }
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            if let icon { Image(systemName: icon).font(Kit.inter(15, 500)).foregroundStyle(Kit.ink).accessibilityHidden(true) }
        }
        .padding(.vertical, Spacing.x8).frame(minHeight: Spacing.rowHeight).contentShape([.interaction, .accessibility], .rect)
        .overlay(alignment: .bottom) { Hairline() }
    }
}

/// How you sign in, who can open the app and find you, where you are signed in, your data, and leaving.
struct SecurityPage: View {
    @Environment(Social.self) private var social
    @Environment(Lock.self) private var lock
    @State private var account: (email: String?, way: SocialAPI.Way) = (nil, .email)
    @State private var devices: [SignedIn] = []
    @State private var attempt = Try()
    @State private var file: URL?
    @State private var deleting = false
    @State private var leaving: SignedIn?

    var body: some View {
        HeroPage(title: "Account and security") {
            VStack(alignment: .leading, spacing: 0) {
                heading("Sign in", first: true)
                SettingRow(account.way == .email ? "A code by email" : account.way == .apple ? "Apple" : "Google", detail: account.email)
                Text("There is no password, so there is none to steal. Whoever can open \(account.way == .email ? "this mailbox" : account.way == .apple ? "this Apple Account" : "this Google account") can open your Cursive, so keep it safe.")
                    .kitType(.secondary).foregroundStyle(Kit.muted).padding(.top, Spacing.x12)

                heading("Privacy")
                if Lock.possible {
                    Toggle("Open with \(Lock.name)", isOn: Binding { lock.on } set: { on in Task { await lock.set(on) } }).toggleStyle(KitSwitch()).frame(minHeight: Spacing.rowHeight)
                    Text("Asked after a minute away. Never while you record.").kitType(.secondary).foregroundStyle(Kit.muted).padding(.bottom, Spacing.x8)
                }
                Toggle("Found by username", isOn: Binding { social.me?.findable ?? true } set: { on in attempt { try await social.setFindable(on) } }).toggleStyle(KitSwitch()).frame(minHeight: Spacing.rowHeight)
                Text("When off, only friends and people in your plans can see you.").kitType(.secondary).foregroundStyle(Kit.muted)

                heading("Where you are signed in")
                ForEach(devices) { d in
                    HStack(spacing: Spacing.x12) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(d.device.isEmpty ? "Unknown device" : d.device).kitType(.text, 550).foregroundStyle(Kit.ink)
                            Text(d.this ? "This phone" : "Last used \(Say.day(d.seen, weekday: false))").kitType(.secondary).foregroundStyle(Kit.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if !d.this { KitButton(text: "Sign out", style: .quiet) { leaving = d }.accessibilityLabel("Sign out \(d.device)") }
                    }
                    .frame(minHeight: 66).overlay(alignment: .bottom) { Hairline() }
                }
                if devices.contains(where: { !$0.this }) { button("Sign out everywhere else") { attempt { try await social.signOutOthers(); await load() } } }

                if !social.blocked.isEmpty {
                    heading("Blocked")
                    ForEach(social.blocked) { p in
                        HStack(spacing: Spacing.x12) {
                            Avatar(p); Text(p.name).kitType(.text, 550).foregroundStyle(Kit.ink).frame(maxWidth: .infinity, alignment: .leading)
                            KitButton(text: "Unblock", style: .quiet) { attempt { try await social.unblock(p) } }.accessibilityLabel("Unblock \(p.name)")
                        }
                        .frame(minHeight: 66).overlay(alignment: .bottom) { Hairline() }
                    }
                }

                heading("Your data")
                if let file { ShareLink(item: file) { SettingRow("Save or send the file", icon: "square.and.arrow.up") } }
                else { button("Get a copy of your data") { attempt { file = try await social.myData() } } }
                button("Sign out") { attempt { await social.signOut(); lock.forget() } }
                button("Delete your account") { deleting = true }
                if let p = attempt.problem { Text(p).kitType(.secondary).foregroundStyle(Kit.ink).padding(.vertical, Spacing.x12).accessibilityIdentifier("socialProblem") }
            }
            .kitType(.text).foregroundStyle(Kit.ink).buttonStyle(Pressed())
        }
        .task { await load() }
        .confirmationDialog("Your name, photo, friends, shared plans and messages are deleted for good. Outings and saved places on this phone stay. A Pro subscription is cancelled in the iPhone’s Settings.", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) { attempt { guard await Lock.ask("Delete your Cursive account.") else { return }; try await social.deleteAccount(apple: account.way == .apple ? await AppleCode.fresh() : nil); lock.forget() } }
        }
        .confirmationDialog("It can take up to an hour before that phone is out.", isPresented: Binding { leaving != nil } set: { if !$0 { leaving = nil } }, titleVisibility: .visible, presenting: leaving) { d in
            Button("Sign out \(d.device)", role: .destructive) { attempt { try await social.signOut(d); await load() } }
        }
    }
    private func load() async {
        account = await social.api.account
        #if DEBUG
        if account.email == nil { account.email = "sam@example.com" }
        #endif
        await social.loadBlocked()
        if let d = try? await social.devices() { devices = d }
    }
    private func button(_ s: String, _ action: @escaping () -> Void) -> some View { Button(action: action) { SettingRow(s) } }
    private func heading(_ s: String, first: Bool = false) -> some View {
        Text(s).kitType(.heading).padding(.top, first ? 0 : Spacing.section).padding(.bottom, Spacing.x8).accessibilityAddTraits(.isHeader)
    }
}
