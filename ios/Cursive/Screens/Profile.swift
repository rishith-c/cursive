import LocalAuthentication
import SwiftData
import SwiftUI

/// Someone's photo in a circle, or their two letters until it is here: on a small sky where the picture is large.
struct Avatar: View {
    @Environment(Social.self) private var social
    var profile: Profile?, name: String, size: CGFloat = 40
    init(_ p: Profile, size: CGFloat = 40) { profile = p; name = p.name; self.size = size }
    init(_ m: Member, size: CGFloat = 40) { profile = m.profiles; name = m.name; self.size = size }
    var body: some View {
        Group {
            if let path = profile?.avatar_path, let face = social.faces[path] { Image(uiImage: face).resizable().scaledToFill().frame(width: size, height: size).clipShape(.circle) }
            else if size >= 60 {
                Text(Person(id: "", name: name).initials).font(Kit.font("Manrope", size * 0.34, 700, .title)).lineLimit(1).minimumScaleFactor(0.4).foregroundStyle(.white)
                    .padding(Spacing.x8).frame(width: size, height: size).background(Circle().fill(LinearGradient.blue))
            }
            else { Initials(name: name, size: size) }
        }
        .accessibilityHidden(true)
        .task(id: profile?.avatar_path) { if let path = profile?.avatar_path { await social.fetchFace(path) } }
    }
}

/// You, as your friends see you, and under it what only this phone knows.
struct ProfilePage: View {
    @Environment(Social.self) private var social
    /// Handed over by You, and not needed here any more.
    var finder: Finder?
    @Query(Outings.newestFirst) private var outings: [Outing]
    @State private var editing = false

    var body: some View {
        PaperPage {
            if let me = social.me {
                Avatar(me, size: 96)
                PageTitle(me.name).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x16).accessibilityAddTraits(.isHeader)
                Text(["@\(me.handle)", social.home].compactMap { $0 }.joined(separator: " · ")).kitType(.text).foregroundStyle(Kit.soft).padding(.top, Spacing.x4)
                if let story { Text(story).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x4) }
                SignGroup {
                    Button { editing = true } label: { SignLine("pencil", tr("Edit"), tall: 56) }.accessibilityLabel(tr("Edit profile"))
                    NavigationLink { AvatarPage() } label: { SignLine("person.crop.circle", tr("Your avatar"), tall: 56) }
                    NavigationLink { CodePage() } label: { SignLine("qrcode", tr("Your QR code"), tall: 56) }
                    NavigationLink { MembershipPage() } label: { SignLine("ticket", tr("Membership"), tall: 56) }
                    NavigationLink { FriendsPage() } label: { SignLine("person.2", tr("Friends"), tall: 56) }
                    NavigationLink { SecurityPage() } label: { SignLine("lock", tr("Account and security"), tall: 56) }
                }
                .padding(.top, Spacing.x24)
            }
        }
        .task { if let me = social.me { _ = await social.homeOf(me.id) } }
        .kitSheet(isPresented: $editing) { NamePage() }
    }

    /// "12 outings, 48.3 mi. Only you see this." Kept on this phone, never on the profile friends see.
    private var story: String? {
        guard !outings.isEmpty else { return nil }
        let metres = outings.reduce(0) { $0 + $1.metres }
        guard metres > 0 else { return outings.count == 1 ? tr("1 outing. Only you see this.") : tr("\(outings.count) outings. Only you see this.") }
        return outings.count == 1 ? tr("1 outing, \(Gem.distance(metres)). Only you see this.") : tr("\(outings.count) outings, \(Gem.distance(metres)). Only you see this.")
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
    /// What can be wrong: we get the English words, the person reads their own.
    private enum Wrong: String, CaseIterable {
        case photo = "Their photo", name = "Their name", manner = "How they behave", pretends = "They pretend to be someone else"
        var words: String { switch self { case .photo: tr("Their photo"); case .name: tr("Their name"); case .manner: tr("How they behave"); case .pretends: tr("They pretend to be someone else") } }
    }

    var body: some View {
        let together = social.plans.filter { p in p.plan_members.contains { $0.user_id == profile.id && $0.rsvp != .no } }
        PaperPage {
            Avatar(profile, size: 96)
            PageTitle(profile.name).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x16).accessibilityAddTraits(.isHeader)
            Text(["@\(profile.handle)", home].compactMap { $0 }.joined(separator: " · ")).kitType(.text).foregroundStyle(Kit.soft).padding(.top, Spacing.x4)
            if !together.isEmpty {
                PartHead(tr("Plans together")).padding(.top, Spacing.x24)
                SignGroup {
                    ForEach(together) { p in
                        NavigationLink { ChatPage(plan: p) } label: { SignLine("calendar", p.details.placeName, under: Tongue.known(p.details.momentName) + Tongue.comma + Say.day(p.details.moment, zone: p.details.clock), tall: 64) }
                    }
                }
            }
            SignGroup {
                if social.friends.contains(where: { $0.id == profile.id }) { Button { asking = .remove } label: { SignLine("person.badge.minus", tr("Remove friend"), end: .none, tall: 56) } }
                Button { asking = .report } label: { SignLine("exclamationmark.bubble", tr("Report"), end: .none, tall: 56) }
                Button { asking = .block } label: { SignLine("hand.raised", tr("Block"), end: .none, tall: 56) }
            }
            .padding(.top, Spacing.x24)
            if let p = attempt.problem ?? (told ? tr("Thank you. Your report was sent.") : nil) { Text(p).kitType(.secondary).padding(.top, Spacing.x12) }
        }
        .onChange(of: told) { if told { AccessibilityNotification.Announcement(tr("Your report was sent.")).post() } }
        .task { home = await social.homeOf(profile.id) }
        .confirmationDialog(asking == .block ? tr("They will not find you, write to you or see your plans.") : asking == .report ? tr("What is wrong?") : tr("You can ask each other again later."),
                            isPresented: Binding { asking != nil } set: { if !$0 { asking = nil } }, titleVisibility: .visible, presenting: asking) { a in
            switch a {
            case .remove: Button(tr("Remove \(profile.name)"), role: .destructive) { attempt { try await social.remove(profile); dismiss() } }
            case .block: Button(tr("Block \(profile.name)"), role: .destructive) { attempt { try await social.block(profile); dismiss() } }
            case .report: ForEach(Wrong.allCases, id: \.self) { why in
                Button(why.words) { attempt { try await social.report(person: profile, reason: why.rawValue); told = true } } }
            }
        }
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
    /// Whether they have a second step; nil where it is not offered.
    @State private var second: Bool?
    @State private var adding = false
    @State private var clearing = false
    @State private var ending = false

    /// The way in, its sign, and who can use it.
    private var way: (icon: String, name: String, who: String) {
        switch account.way {
        case .email: ("envelope", tr("A code by email"), tr("There is no password. Whoever can open this mailbox can open your Cursive."))
        case .apple: ("apple.logo", "Apple", tr("There is no password. Whoever can open this Apple Account can open your Cursive."))
        default: ("globe", "Google", tr("There is no password. Whoever can open this Google account can open your Cursive."))
        }
    }
    /// What this phone asks with, and its sign.
    private var opens: (icon: String, name: String) {
        let c = LAContext(); _ = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return switch c.biometryType { case .touchID: ("touchid", tr("Open with Touch ID")); case .faceID: ("faceid", tr("Open with Face ID")); default: ("faceid", tr("Open with your passcode")) }
    }

    var body: some View {
        PaperPage(title: tr("Account and security")) {
            PartHead(tr("Sign in"))
            SignGroup {
                SignLine(way.icon, way.name, under: account.email, end: .none, tall: 56)
                if let second { flip("key", tr("Two-step sign-in"), tr("Also ask for a code from your Passwords app"), Binding { second } set: { on in if on { attempt { if await Lock.ask(tr("Turn on two-step sign-in.")) { adding = true } } } else { ending = true } }) }
            }
            quiet(second == true ? tr("There is no password. A new phone also needs a code from your Passwords app.") : way.who)

            PartHead(tr("Privacy")).padding(.top, Spacing.x24)
            SignGroup {
                if Lock.possible { flip(opens.icon, opens.name, tr("Asked after a minute away, never while you record"), Binding { lock.on } set: { on in Task { await lock.set(on) } }) }
                flip("at", tr("Found by username"), tr("When off, only friends and people in your plans see you"), Binding { social.me?.findable ?? true } set: { on in attempt { try await social.setFindable(on) } })
            }

            PartHead(tr("Where you are signed in")).padding(.top, Spacing.x24)
            SignGroup {
                ForEach(devices) { d in
                    HStack(spacing: Spacing.x12) {
                        SignLine(d.device.contains("iPad") ? "ipad" : "iphone", d.device.isEmpty ? tr("Unknown device") : d.device, under: d.this ? tr("This phone") : tr("Last used \(Say.day(d.seen, weekday: false))"), end: .none, tall: 64)
                        if !d.this { KitButton(text: tr("Sign out"), style: .quiet) { leaving = d }.accessibilityLabel(tr("Sign out \(d.device)")) }
                    }
                }
                if devices.contains(where: { !$0.this }) { button("rectangle.portrait.and.arrow.forward", tr("Sign out everywhere else")) { clearing = true } }
            }

            if !social.blocked.isEmpty {
                PartHead(tr("Blocked")).padding(.top, Spacing.x24)
                ForEach(social.blocked) { p in
                    HStack(spacing: Spacing.x12) {
                        Avatar(p); Text(p.name).kitType(.text, 550).frame(maxWidth: .infinity, alignment: .leading)
                        KitButton(text: tr("Unblock"), style: .quiet) { attempt { try await social.unblock(p) } }.accessibilityLabel(tr("Unblock \(p.name)"))
                    }
                    .frame(minHeight: 64)
                }
            }

            PartHead(tr("Your data")).padding(.top, Spacing.x24)
            SignGroup {
                if let file { ShareLink(item: file) { SignLine("square.and.arrow.up", tr("Save or send the file"), end: .none, tall: 56) } }
                else { button("square.and.arrow.down", tr("Get a copy of your data")) { attempt { file = try await social.myData() } } }
                button("rectangle.portrait.and.arrow.forward", tr("Sign out")) {
                    attempt {
                        // The lock goes with the account: not at one tap of whoever holds the phone.
                        if lock.on { guard await Lock.ask(tr("Turn off the lock.")) else { return } }
                        await social.signOut(); lock.forget()
                    }
                }
                button("trash", tr("Delete your account")) { deleting = true }
            }
            if let p = attempt.problem { Text(p).kitType(.secondary).padding(.vertical, Spacing.x12).accessibilityIdentifier("socialProblem") }
        }
        .task { await load() }
        .navigationDestination(isPresented: $adding) { SecondStepPage { second = true } }
        .confirmationDialog(tr("A new phone then needs no second code."), isPresented: $ending, titleVisibility: .visible) {
            Button(tr("Turn off"), role: .destructive) { attempt { if await Lock.ask(tr("Turn off two-step sign-in.")) { try await social.endSecond(); second = false } } }
        }
        .confirmationDialog(tr("Your name, photo, friends, shared plans and messages are deleted for good. Outings and saved places on this phone stay. Deleting your account does not stop the payments for a membership. Cancel it in the iPhone’s Settings."), isPresented: $deleting, titleVisibility: .visible) {
            Button(tr("Delete account"), role: .destructive) { attempt { try await delete() } }
        }
        .confirmationDialog(tr("It can take up to an hour before the other phones are out."), isPresented: $clearing, titleVisibility: .visible) {
            Button(tr("Sign out everywhere else"), role: .destructive) { attempt { try await social.signOutOthers(); await load() } }
        }
        .confirmationDialog(tr("It can take up to an hour before that phone is out."), isPresented: Binding { leaving != nil } set: { if !$0 { leaving = nil } }, titleVisibility: .visible, presenting: leaving) { d in
            Button(tr("Sign out \(d.device)"), role: .destructive) { attempt { try await social.signOut(d); await load() } }
        }
    }
    private func delete() async throws {
        guard await Lock.ask(tr("Delete your Cursive account.")) else { return }
        var code: String?
        // Cancel on Apple's sheet is a change of mind, and there is no way back from this.
        if account.way == .apple { do { code = try await AppleCode.fresh() } catch { return } }
        try await social.deleteAccount(apple: code); lock.forget()
    }
    private func load() async {
        account = await social.api.account
        #if DEBUG
        if account.email == nil { account.email = "sam@example.com" }
        #endif
        await social.loadBlocked()
        if let d = try? await social.devices() { devices = d }
        second = await social.second() ?? second
    }
    private func button(_ icon: String, _ s: String, _ action: @escaping () -> Void) -> some View { Button(action: action) { SignLine(icon, s, end: .none, tall: 56) } }
    private func quiet(_ s: String) -> some View { Text(s).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x4) }
    /// A switch with a word on what it does; VoiceOver says the name first and the word after it.
    private func flip(_ icon: String, _ name: String, _ what: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) { SignLine(icon, name, under: what, end: .none, tall: 64) }.toggleStyle(KitSwitch()).accessibilityLabel(name).accessibilityHint(what)
    }
}
