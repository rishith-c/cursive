import PhotosUI
import SwiftUI

/// The name and username friends see: asked after the first sign-in, and changed here later.
struct NamePage: View {
    /// At the door, after signing out again: back to the first step.
    var restart: () -> Void = {}
    @Environment(Social.self) private var social
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var handle = ""
    /// The username follows the name until it is typed itself.
    @State private var own = false
    @State private var busy = false
    @State private var problem: String?
    @FocusState private var field: Field?
    private enum Field { case name, handle }
    /// The town is being looked for: the page is only that.
    @FocusState private var looking: Bool
    @Environment(\.door) private var gate
    @State private var home = ""
    @State private var picked: PhotosPickerItem?
    /// The photo as it will be, until it is saved; `removed` when the old one goes.
    @State private var face: UIImage?
    @State private var removed = false
    @State private var leaving = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Standing {
            VStack(alignment: .leading, spacing: Spacing.x8) {
                // The list of towns needs the room above the keyboard.
                if let me = social.me, !looking { photo(me).padding(.bottom, Spacing.x16) }
                PageTitle(looking ? tr("Where’s home?") : social.signedIn ? tr("Your profile") : tr("What’s your name?")).accessibilityAddTraits(.isHeader)
                if !looking { Text(tr("Friends see this in plans and chats.")).kitType(.text).foregroundStyle(Kit.muted) }
                Color.clear.frame(height: Spacing.x8)
                if !looking {
                line("person", tr("Name"), $name, .name).textContentType(.name).submitLabel(.next).onSubmit { field = .handle }
                line("at", tr("Username"), $handle, .handle).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.done).onSubmit(save)
                }
                if social.signedIn { TownField(prompt: tr("Home, seen by friends"), town: home, typing: $looking) { home = $0?.short ?? "" } }
                if let problem { Text(problem).kitType(.secondary).accessibilityIdentifier("socialProblem") }
                // The account is there since the sign-in, and Settings is not yet (Apple guideline 5.1.1).
                if !social.signedIn { KitButton(text: tr("Delete account"), style: .quiet, enabled: !busy) { leaving = true }.frame(maxWidth: .infinity) }
            }
            .foregroundStyle(Kit.ink).animation(still ? nil : .easeOut(duration: 0.25), value: looking)
        }
        .actionBar {
            if looking { EmptyView() }
            else if !gate { KitButton(text: tr("Not now"), style: .quiet) { dismiss() } }
            else { KitButton(text: tr("Sign out"), style: .quiet, enabled: !busy) { Task { await social.signOut(); restart() } } }
        } main: {
            if looking { EmptyView() }
            else if busy { KitWaiting(text: tr("Saving")) }
            else { KitButton(text: social.signedIn ? tr("Save") : tr("Continue"), enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty && handle.count >= 3, action: save) }
        }
        .onAppear { if let me = social.me { name = me.name; handle = me.handle; own = true; home = social.home ?? "" } else { field = .name } }
        .task { if let me = social.me, social.home == nil, let said = await social.homeOf(me.id), home.isEmpty { home = said } }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task { if let d = try? await item.loadTransferable(type: Data.self), let i = UIImage(data: d) { face = UIImage(data: Social.square(i)); removed = false } else { problem = tr("That photo could not be opened.") } }
        }
        .task { if !social.signedIn, name.isEmpty, let given = await social.api.givenName { name = given } }
        .onChange(of: name) { _, n in if n.unicodeScalars.count > 40 { name = n.cut(40) }; if !own { handle = Social.handle(n) } }
        .onChange(of: handle) { _, h in let clean = Social.handle(h); if clean != h { handle = clean }; if field == .handle { own = true } }
        .interactiveDismissDisabled(busy)
        .confirmationDialog(tr("Your name, photo, friends, shared plans and messages are deleted for good. Outings and saved places on this phone stay. Deleting your account does not stop the payments for a membership. Cancel it in the iPhone’s Settings."), isPresented: $leaving, titleVisibility: .visible) {
            Button(tr("Delete account"), role: .destructive, action: leave)
        }
    }

    /// Signed in, no name yet, and a change of mind: the account goes, and the page is the first step again.
    private func leave() {
        guard !busy else { return }
        busy = true; problem = nil
        Task {
            defer { busy = false }
            guard await Lock.ask(tr("Delete your Cursive account.")) else { return }
            var code: String?
            // Cancel on Apple's sheet is a change of mind.
            if await social.api.account.way == .apple { do { code = try await AppleCode.fresh() } catch { return } }
            do { try await social.deleteAccount(apple: code); restart() } catch { problem = (error as? SocialError ?? .server).words }
        }
    }

    private func photo(_ me: Profile) -> some View {
        HStack(spacing: Spacing.x16) {
            Group {
                if let face { Image(uiImage: face).resizable().scaledToFill().frame(width: 96, height: 96).clipShape(.circle) }
                else if removed { Initials(name: name, size: 96) }
                else { Avatar(me, size: 96) }
            }
            VStack(alignment: .leading, spacing: 0) {
                let words = Text(face == nil && (me.avatar_path == nil || removed) ? tr("Add a photo") : tr("Change photo")).kitType(.text, 550).frame(minHeight: 44).contentShape(.rect)
                PhotosPicker(selection: $picked, matching: .images) { words }
                if face != nil || me.avatar_path != nil && !removed { Button { face = nil; picked = nil; removed = true } label: { Text(tr("Remove photo")).kitType(.text).frame(minHeight: 44).contentShape(.rect) } }
            }
            .buttonStyle(Pressed())
        }
    }

    private func line(_ icon: String, _ title: String, _ text: Binding<String>, _ f: Field) -> some View {
        SignField(icon: icon) { TextField("", text: text, prompt: Text(title).foregroundStyle(Kit.muted)).focused($field, equals: f).accessibilityLabel(title) }.onTapGesture { field = f }
    }

    private func save() {
        guard !busy else { return }
        busy = true; problem = nil
        Task {
            do {
                let first = !social.signedIn
                try await social.introduce(name: name, handle: handle)
                if !first {
                    try await social.setHome(home)
                    if let face { try await social.setFace(face) } else if removed { try await social.setFace(nil) }
                }
                dismiss()
            }
            catch { problem = (error as? SocialError ?? .server).words }
            busy = false
        }
    }
}

/// Runs something that talks to the server, and keeps the reason when it fails.
@MainActor @Observable final class Try {
    var busy = false
    var problem: String?
    func callAsFunction(_ work: @escaping () async throws -> Void) {
        guard !busy else { return }
        busy = true; problem = nil
        Task { do { try await work() } catch { problem = (error as? SocialError ?? .server).words }; busy = false }
    }
}

/// Friends: who asked you, who you have, and adding one by username.
struct FriendsPage: View {
    @Environment(Social.self) private var social
    @State private var search = ""
    @State private var found: Profile?
    @State private var none = false
    @State private var attempt = Try()
    @State private var editing = false
    @State private var asked: Set<UUID> = []
    /// The friend whose choices are open.
    @State private var about: Profile?
    @State private var told = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        PaperPage(title: tr("Friends"), under: social.me.map { "@\($0.handle)" }) {
            if social.signedIn { page } else {
                Text(tr("Plan with friends, and talk about it in one place.")).kitType(.text).foregroundStyle(Kit.muted)
                KitButton(text: tr("Sign in")) { editing = true }.padding(.top, Spacing.x24)
            }
        }
        .task { while !Task.isCancelled { await social.refresh(); try? await Task.sleep(for: .seconds(15)) } }
        .kitSheet(isPresented: $editing) { Introduction() }
        .confirmationDialog(about?.name ?? "", isPresented: Binding { about != nil } set: { if !$0 { about = nil } }, titleVisibility: .visible, presenting: about) { p in
            Button(tr("Remove friend")) { attempt { try await social.remove(p) } }
            Button(tr("Report")) { attempt { try await social.report(person: p, reason: "Reported from Friends"); told = true } }
            Button(tr("Block"), role: .destructive) { attempt { try await social.block(p) } }
        }
        .alert(tr("Thank you. Your report was sent."), isPresented: $told) { Button(tr("OK")) {} }
    }

    @ViewBuilder private var page: some View {
        KitField(text: $search, prompt: tr("Add by username")) { look() }.textInputAutocapitalization(.never).autocorrectionDisabled()
        if let problem = attempt.problem ?? (none ? tr("Nobody has that username.") : nil) { Text(problem).kitType(.secondary).padding(.top, Spacing.x12) }
        if let found {
            row(found) {
                if let word = known(found) { Text(word).kitType(.secondary).foregroundStyle(Kit.muted) }
                else { WordPill(text: tr("Add"), filled: true) { attempt { try await social.ask(found); asked.insert(found.id) } } }
            }
            .padding(.top, Spacing.x8)
        }
        ForEach(social.asking) { f in
            if let p = f.from {
                // By their username: a name and a photo anybody can copy.
                row(p, opens: true, asks: true) {
                    WordPill(text: tr("No")) { attempt { try await social.remove(p) } }.accessibilityLabel(tr("Say no to \(p.name)"))
                    WordPill(text: tr("Accept"), filled: true) { Haptics.play(.click); attempt { try await social.accept(f) } }.accessibilityLabel(tr("Accept \(p.name)"))
                }
                .padding(.top, Spacing.x8)
            }
        }
        if !social.asking.isEmpty || found != nil { Hairline().padding(.top, Spacing.x8) }
        VStack(alignment: .leading, spacing: 0) {
            if social.friends.isEmpty { Text(tr("None yet. Tell a friend your username, or type theirs above.")).kitType(.text).foregroundStyle(Kit.muted) }
            ForEach(social.friends) { p in row(p, opens: true) { Sign("ellipsis", tr("More for \(p.name)")) { about = p } } }
            if !social.blocked.isEmpty {
                PartHead(tr("Blocked")).padding(.top, Spacing.x24)
                ForEach(social.blocked) { p in row(p) { WordPill(text: tr("Unblock")) { attempt { try await social.unblock(p) } } } }
            }
            Hairline().padding(.vertical, Spacing.x8)
            Button { editing = true } label: { SignRow(icon: "person.crop.circle", text: tr("Edit your profile")) }
        }
        .padding(.top, Spacing.x8)
    }

    /// What someone who was found already is to you.
    private func known(_ p: Profile) -> String? { p.id == social.me?.id ? tr("You") : social.friends.contains { $0.id == p.id } ? tr("Friends") : asked.contains(p.id) ? tr("Asked") : nil }
    /// `asks`: two words to answer with. Where they are too long to stand beside the name they stand under it, never broken.
    private func row(_ p: Profile, opens: Bool = false, asks: Bool = false, @ViewBuilder _ end: () -> some View) -> some View {
        let face = HStack(spacing: Spacing.x12) {
            Avatar(p, size: 48)
            VStack(alignment: .leading, spacing: 0) {
                Text(p.name).kitType(.text, 600).foregroundStyle(Kit.ink)
                Text(verbatim: "@\(p.handle)").kitType(.secondary).foregroundStyle(Kit.muted)
            }
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape([.interaction, .accessibility], .rect)
        let who = Group { if opens { NavigationLink { FriendPage(profile: p) } label: { face } } else { face } }, signs = HStack(spacing: Spacing.x8, content: end)
        return Group {
            if type.isAccessibilitySize { VStack(alignment: .leading, spacing: Spacing.x8) { who; signs } }
            else if asks {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.x8) { who; signs.fixedSize() }
                    VStack(alignment: .leading, spacing: Spacing.x8) { who; HStack(spacing: Spacing.x12) { Color.clear.frame(width: 48, height: 0); signs } }.padding(.vertical, Spacing.x8)
                }
            } else { HStack(spacing: Spacing.x8) { who; signs } }
        }
        .frame(minHeight: 72)
    }
    private func look() { attempt { none = false; found = nil; found = try await social.find(search); none = found == nil } }
}

/// Someone's first letter on a soft sky, in rows and beside messages: the same name always has the same one.
struct Initials: View {
    var name: String, size: CGFloat = 40
    private static let skies = [("#bee1ed", "#7fa3bc", "#1d2f3a"), ("#ffe2bb", "#eca287", "#4d271d"), ("#c7e0d2", "#8bb1a9", "#17302a"), ("#f8e9bd", "#dcb56c", "#43300f")]
    var body: some View {
        let sky = Self.skies[Int(name.unicodeScalars.reduce(1) { $0 &* 31 &+ $1.value } % 4)]
        Text(Person(id: "", name: name).initials.prefix(1)).font(Kit.font("Manrope", size * 0.4, 720, .body)).foregroundStyle(Color(hex: sky.2)).dynamicTypeSize(.large)
            .frame(width: size, height: size).background(LinearGradient(colors: [Color(hex: sky.0), Color(hex: sky.1)], startPoint: .topLeading, endPoint: .bottomTrailing), in: .circle).accessibilityHidden(true)
    }
}

/// Whoever is in a plan, as round faces over one another: friends on Cursive, then those named when it was made. Nothing
/// where you are alone.
struct Faces: View {
    @Environment(Social.self) private var social
    var plan: Plan, size: CGFloat = 36
    var body: some View {
        let coming = social.shared(plan)?.coming ?? [], all = coming.count + plan.crew.count
        if coming.count > 1 || !plan.crew.isEmpty {
            HStack(spacing: -Spacing.x8) {
                ForEach(coming.prefix(4)) { edge(Avatar($0, size: size)) }
                ForEach(plan.crew.prefix(max(0, 4 - coming.count))) { edge(Initials(name: $0.name, size: size)) }
                if all > 4 { edge(Text("+\(all - 4)").kitType(.fine, 600).foregroundStyle(Kit.ink).dynamicTypeSize(.large).frame(width: size, height: size).background(Kit.track, in: .circle)) }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel((coming.map(\.name) + plan.crew.map(\.name)).listed)
        }
    }
    private func edge(_ face: some View) -> some View { face.overlay { Circle().stroke(Kit.paper, lineWidth: 2).frame(width: size + 2, height: size + 2) } }
}

/// A plan's chat: the place and the faces at the top on a morning's sky, what was said under it, a frosted field at the foot.
struct ChatPage: View {
    @Environment(Social.self) private var social
    @Environment(\.dismiss) private var dismiss
    var plan: SharedPlan
    @Environment(\.scenePhase) private var phase
    /// The host was blocked: there is no chat to come back to.
    @State private var left = false
    @State private var text = ""
    @State private var about: ChatMessage?
    @State private var told: String?
    @State private var attempt = Try()
    @FocusState private var typing: Bool

    private var now: SharedPlan { social.plans.first { $0.id == plan.id } ?? plan }

    var body: some View {
        let all = social.messages(plan.id)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if all.isEmpty { Text(tr("Say something about the plan. Everyone who is in can read it.")).kitType(.text).foregroundStyle(Kit.muted).padding(.top, Spacing.x24) }
                ForEach(Array(all.enumerated()), id: \.element.id) { i, m in bubble(m, after: i > 0 ? all[i - 1] : nil) }
            }
            .padding(.horizontal, Kit.margin).padding(.vertical, Spacing.x16)
        }
        .defaultScrollAnchor(all.isEmpty ? .top : .bottom)
        .scrollDismissesKeyboard(.interactively)
        .fadesUnderClock()
        .safeAreaInset(edge: .top, spacing: 0) { top }
        .floatingBar { write }
        .background(alignment: .top) { SkyGround().frame(height: 360).ignoresSafeArea() }
        .background(Kit.paper)
        .toolbarVisibility(.hidden, for: .navigationBar)
        // Two and a half seconds apart while the chat is open; the server allows it, and a phone in a pocket asks nothing.
        .task(id: phase) { while !Task.isCancelled, phase == .active { await social.read(plan.id); if !Task.isCancelled { social.seen(plan.id) }; try? await Task.sleep(for: .seconds(2.5)) } }
        .task(id: phase) { while !Task.isCancelled, phase == .active { try? await Task.sleep(for: .seconds(20)); await social.refresh() } }
        .onChange(of: all.count, initial: true) { if phase == .active { social.seen(plan.id) } }
        .confirmationDialog(tr("This message"), isPresented: Binding { about != nil } set: { if !$0 { about = nil } }, presenting: about) { m in
            // Whoever has left the plan is hidden by the server, and can be blocked all the same.
            let who = person(m) ?? Profile(id: m.sender, handle: "", name: tr("Someone"))
            Button(tr("Report message")) { attempt { try await social.report(message: m, reason: "Reported from chat"); told = tr("Thank you. Your report was sent.") } }
            Button(tr("Block \(who.name)"), role: .destructive) { attempt {
                try await social.block(who)
                left = who.id == plan.owner
                told = left ? tr("\(who.name) is blocked, and you have left the plan.") : social.hosts(plan) ? tr("\(who.name) is blocked and out of the plan.") : tr("You will not see \(who.name)’s messages any more.")
            } }
        }
        .alert(told ?? attempt.problem ?? "", isPresented: Binding { told != nil || attempt.problem != nil } set: { if !$0 { told = nil; attempt.problem = nil } }) { Button(tr("OK")) { if left { dismiss() } } }
    }

    private func person(_ m: ChatMessage) -> Profile? { now.plan_members.first { $0.user_id == m.sender }?.profiles }

    private var top: some View {
        HStack(spacing: Spacing.x12) {
            BackSign()
            VStack(alignment: .leading, spacing: 0) {
                Text(now.details.placeName).kitType(.text, 700).foregroundStyle(Kit.ink).accessibilityAddTraits(.isHeader)
                Text(PlanWords.when(now.details)).kitType(.fine).foregroundStyle(Kit.soft)
            }
            .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Faces(plan: now.details, size: 36)
        }
        .padding(.horizontal, Kit.margin).padding(.vertical, Spacing.x8).dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private func bubble(_ m: ChatMessage, after before: ChatMessage?) -> some View {
        let mine = m.sender == social.me?.id, long = before.map { m.created_at.timeIntervalSince($0.created_at) > 3_600 } ?? true
        let same = before?.sender == m.sender && !long, sent = !social.waiting.contains { $0.id == m.id }, failed = social.failed.contains(m.id)
        let name = now.plan_members.first { $0.user_id == m.sender }?.called(social.friends) ?? tr("Someone")
        return VStack(alignment: mine ? .trailing : .leading, spacing: Spacing.x4) {
            if long {
                Text(m.created_at.formatted(Calendar.current.isDateInToday(m.created_at) ? .dateTime.hour().minute() : .dateTime.weekday(.wide).hour().minute()))
                    .kitType(.fine).foregroundStyle(Kit.muted).frame(maxWidth: .infinity).padding(.vertical, Spacing.x12)
            }
            if !mine, !same { Text(name).kitType(.fine).foregroundStyle(Kit.muted).padding(.leading, Spacing.x16) }
            Bubble(text: Kindness.mild(m.body), mine: mine)
                .opacity(sent || failed ? 1 : 0.6)
                .onLongPressGesture { if !mine { Haptics.play(.click); about = m } }
                .accessibilityElement(children: .ignore).accessibilityLabel("\(mine ? tr("You") : name): \(Kindness.mild(m.body))")
                .accessibilityAction(named: tr("Report or block")) { if !mine { about = m } }
            if failed {
                HStack(spacing: Spacing.x16) {
                    Text(social.refused[m.id] ?? tr("Not sent")).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true)
                    Button(tr("Try again")) { Task { await social.post(m) } }.frame(minHeight: 44)
                    Button(tr("Delete")) { social.drop(m) }.frame(minHeight: 44)
                }
                .kitType(.secondary, 550).foregroundStyle(Kit.ink).buttonStyle(Pressed())
            }
        }
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
        .padding(mine ? .leading : .trailing, Spacing.x48)
        .padding(.top, same ? Spacing.x4 : Spacing.x12)
    }

    private var write: some View {
        HStack(alignment: .bottom, spacing: Spacing.x8) {
            TextField("", text: $text, prompt: Text(tr("Message")).foregroundStyle(Kit.muted), axis: .vertical)
                .kitType(.text).foregroundStyle(Kit.ink).tint(Kit.ink).lineLimit(1...5).focused($typing).accessibilityLabel(tr("Message"))
                .padding(.vertical, Spacing.x12)
            Button {
                let said = text; text = ""; Haptics.play(.click)
                Task { await social.say(said, in: plan.id) }
            } label: {
                Image(systemName: "arrow.up").font(.system(size: 17, weight: .semibold)).foregroundStyle(empty ? Kit.icon : Kit.paper).frame(width: 40, height: 40)
                    .background(empty ? Kit.track : Kit.ink, in: .circle).frame(width: 44, height: 48).contentShape([.interaction, .accessibility], .rect)
            }
            .buttonStyle(Pressed()).disabled(empty).accessibilityLabel(tr("Send")).animation(.easeOut(duration: 0.15), value: empty)
        }
        .padding(.leading, Spacing.x16).padding(.trailing, Spacing.x4)
        .background { RoundedRectangle(cornerRadius: Kit.radius, style: .continuous).fill(Kit.paper.opacity(0.7)).background(.regularMaterial, in: .rect(cornerRadius: Kit.radius, style: .continuous)).shadow(color: .black.opacity(0.08), radius: 12, y: 4) }
        .overlay { RoundedRectangle(cornerRadius: Kit.radius, style: .continuous).strokeBorder(Kit.line) }
        .contentShape(.rect).onTapGesture { typing = true }
        .padding(.horizontal, Kit.margin).padding(.vertical, Spacing.x8)
        .background(alignment: .bottom) { PaperUnderBar() }
    }
    private var empty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// In, maybe or can't, for a plan someone asked you to.
struct AnswerRow: View {
    @Environment(Social.self) private var social
    @Environment(SkyAlerts.self) private var alerts
    var plan: SharedPlan
    var answered: (Member.Answer) -> Void = { _ in }
    @State private var attempt = Try()
    /// After a no the server hides the plan, so the answer is kept here too.
    @State private var said: Member.Answer?
    var body: some View {
        let now = said ?? plan.answer(of: social.me?.id)
        VStack(alignment: .leading, spacing: Spacing.x8) {
            Words(all: [.yes, .maybe, .no], chosen: Binding { now ?? .invited } set: { say($0) }) { $0 == .yes ? tr("I’m in") : $0 == .maybe ? tr("Maybe") : tr("Can’t") }
            if let p = attempt.problem { Text(p).kitType(.secondary).foregroundStyle(Kit.ink) }
        }
        .disabled(attempt.busy)
    }
    private func say(_ a: Member.Answer) { attempt { try await social.answer(a, to: plan); said = a; answered(a); if a != .no { await alerts.askOnce() } } }
}

/// Opens an invitation: from a link, or from a code typed here. Once it is there its place is the page. Whoever opens it
/// is asked along, and the host sees who that is, so a link alone opens nothing for somebody who is signed in.
struct JoinSheet: View {
    @Environment(Social.self) private var social
    @Environment(\.dismiss) private var dismiss
    @Environment(\.guest) private var guest
    private let linked: Bool
    @State private var text: String
    init(text: String = "") { linked = !text.isEmpty; _text = State(initialValue: text) }
    @State private var plan: SharedPlan?
    @State private var photo: Shot?
    @State private var attempt = Try()
    @State private var naming = false

    var body: some View {
        Group {
            if let plan { found(plan, mine: social.hosts(plan)) } else {
                PaperPage(title: guest ? tr("Join a plan for free") : tr("Join a plan"), under: asks ? tr("The host will see your name and photo.") : tr("Paste the link or the code from the message."), closes: true) {
                    if !asks {
                        SignField(icon: "link") {
                            TextField("", text: $text, prompt: Text(tr("Link or code")).foregroundStyle(Kit.muted)).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.go).onSubmit(open).accessibilityLabel(tr("Link or code"))
                        }
                    }
                    if let p = attempt.problem { Text(p).kitType(.secondary).padding(.top, Spacing.x12) }
                }
            }
        }
        .actionBar { EmptyView() } main: {
            if plan != nil { KitButton(text: tr("Done")) { dismiss() } }
            else if attempt.busy { KitWaiting(text: tr("Opening the plan")) }
            else { KitButton(text: tr("Open##an invitation"), enabled: !text.isEmpty, action: open) }
        }
        .onAppear { if linked, !social.signedIn { open() } }
        .kitSheet(isPresented: $naming) { Introduction(invited: guest) { ok in if ok { open() } } }
    }
    /// Came by a link, and nothing went wrong yet: there is nothing to type.
    private var asks: Bool { linked && social.signedIn && attempt.problem == nil }
    private func found(_ plan: SharedPlan, mine: Bool) -> some View {
        ScenePage(tall: 380, words: 240) { Melt { Scenery(gem: plan.details.gem(photo), at: plan.details.moment) } } signs: {} content: {
            VStack(alignment: .leading, spacing: Spacing.x8) {
                OpenName(name: plan.details.placeName)
                HStack(spacing: Spacing.x12) {
                    if let host = plan.host { Avatar(host, size: 40) }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(mine ? tr("This is your plan") : plan.host == nil ? tr("A friend invites you") : tr("\(plan.asker(social.friends)) invites you")).kitType(.text, 600)
                        Text(PlanWords.when(plan.details)).kitType(.secondary).foregroundStyle(Kit.muted)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                if guest, !mine { FreeUntil(plan: plan.details) }
                if !mine { AnswerRow(plan: social.plans.first { $0.id == plan.id } ?? plan).padding(.top, Spacing.x16) }
            }
            .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x16)
        }
        .task { let it = await plan.details.photo(); withAnimation(.easeOut(duration: 0.25)) { photo = it } }
    }
    private func open() {
        attempt {
            guard let code = Social.code(in: text) else { throw SocialError(words: tr("That is not a Cursive link or code.")) }
            guard social.signedIn else { naming = true; return }
            guard let p = try await social.open(code) else { throw SocialError(words: tr("This invitation is over, or the link was changed.")) }
            plan = p
        }
    }
}

extension SharedPlan {
    /// Whoever asks, by their first name, as friends say it.
    var who: String { host.map { $0.name.split(separator: " ").first.map(String.init) ?? $0.name } ?? tr("A friend") }
    func asker(_ friends: [Profile]) -> String { host?.called(friends, as: who) ?? who }
}

/// For someone who has not paid: how long a friend's plan stays open.
struct FreeUntil: View {
    var plan: Plan
    var body: some View {
        Text(tr("This plan and chat are free until \((plan.moment + Social.freeAfter).formatted(.dateTime.month(.abbreviated).day().hour().minute()))."))
            .kitType(.secondary).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("freeUntil")
    }
}

/// A plan in two lines: the place, and when.
struct PlanWords: View {
    var plan: Plan
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x4) {
            Text(plan.placeName).kitType(.heading)
            Text(Self.when(plan)).kitType(.text)
        }
        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }
    static func when(_ plan: Plan) -> String { BestMornings.when(plan.moment, now: Clock.now, zone: plan.clock) }
}

/// The way into a plan's chat, with how much is new in it.
struct ChatSign: View {
    @Environment(Social.self) private var social
    var plan: SharedPlan
    var body: some View {
        let new = social.unread(plan.id)
        NavigationLink { ChatPage(plan: plan) } label: { PaperSign("bubble.left").overlay(alignment: .topTrailing) { NewCount(count: new) } }
            .buttonStyle(Pressed()).accessibilityLabel(new > 0 ? tr("Chat, \(new) new") : tr("Chat")).accessibilityIdentifier("chatLine")
    }
}

/// How many are new, on the corner of a sign.
struct NewCount: View {
    var count: Int
    var body: some View {
        if count > 0 {
            Text("\(count)").font(Kit.font("Manrope", 12, 760, .footnote)).monospacedDigit().foregroundStyle(Kit.ink).dynamicTypeSize(.large).padding(.horizontal, Spacing.x4).frame(minWidth: 18, minHeight: 18)
                .background(Kit.sea, in: .capsule).aside(6, y: -4).accessibilityHidden(true)
        }
    }
}
