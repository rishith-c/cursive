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
    private enum Field { case name, handle, home }
    @Environment(\.door) private var gate
    @State private var home = ""
    @State private var picked: PhotosPickerItem?
    /// The photo as it will be, until it is saved; `removed` when the old one goes.
    @State private var face: UIImage?
    @State private var removed = false

    var body: some View {
        Standing {
            VStack(alignment: .leading, spacing: 0) {
                if let me = social.me { photo(me).padding(.bottom, Spacing.x24) }
                Text(social.signedIn ? "Your profile" : "What’s your name?").kitTitle(!gate ? 30 : 40).foregroundStyle(Kit.ink).accessibilityAddTraits(.isHeader)
                Text("Friends see this in plans and chats.").kitType(.text).foregroundStyle(Kit.muted).padding(.top, Spacing.x8).padding(.bottom, Spacing.x24)
                line("Name", $name, .name).textContentType(.name).submitLabel(.next).onSubmit { field = .handle }
                line("Username", $handle, .handle, before: "@").textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.done).onSubmit(save)
                if social.signedIn { line("Home area, seen by friends", $home, .home).textContentType(.addressCity).submitLabel(.done).onSubmit(save) }
                if let problem { Text(problem).kitType(.secondary).foregroundStyle(Kit.ink).padding(.top, Spacing.x12).accessibilityIdentifier("socialProblem") }
            }
        }
        .actionBar {
            if !gate { KitButton(text: "Not now", style: .quiet) { dismiss() } }
            else { KitButton(text: "Sign out", style: .quiet, enabled: !busy) { Task { await social.signOut(); restart() } } }
        } main: {
            if busy { KitWaiting(text: "Saving") }
            else { KitButton(text: social.signedIn ? "Save" : "Continue", enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty && handle.count >= 3, action: save) }
        }
        .onAppear { if let me = social.me { name = me.name; handle = me.handle; own = true; home = social.home ?? "" } else { field = .name } }
        .task { if let me = social.me, social.home == nil, let said = await social.homeOf(me.id), home.isEmpty { home = said } }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task { if let d = try? await item.loadTransferable(type: Data.self), let i = UIImage(data: d) { face = UIImage(data: Social.square(i)); removed = false } else { problem = "That photo could not be opened." } }
        }
        .task { if !social.signedIn, name.isEmpty, let given = await social.api.givenName { name = given } }
        .onChange(of: name) { _, n in if n.count > 40 { name = String(n.prefix(40)) }; if !own { handle = Social.handle(n) } }
        .onChange(of: handle) { _, h in let clean = Social.handle(h); if clean != h { handle = clean }; if field == .handle { own = true } }
        .interactiveDismissDisabled(busy)
    }

    private func photo(_ me: Profile) -> some View {
        HStack(spacing: Spacing.x16) {
            Group {
                if let face { Image(uiImage: face).resizable().scaledToFill().frame(width: 96, height: 96).clipShape(.circle) }
                else if removed { Initials(name: name, size: 96) }
                else { Avatar(me, size: 96) }
            }
            VStack(alignment: .leading, spacing: 0) {
                let words = Text(face == nil && (me.avatar_path == nil || removed) ? "Add a photo" : "Change photo").kitType(.text, 550).frame(minHeight: 44).contentShape(.rect)
                PhotosPicker(selection: $picked, matching: .images) { words }
                if face != nil || me.avatar_path != nil && !removed { Button { face = nil; picked = nil; removed = true } label: { Text("Remove photo").kitType(.text).frame(minHeight: 44).contentShape(.rect) } }
            }
            .foregroundStyle(Kit.ink).buttonStyle(Pressed())
        }
    }

    private func line(_ title: String, _ text: Binding<String>, _ f: Field, before: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x4) {
            Text(title).kitType(.secondary).foregroundStyle(Kit.muted).accessibilityHidden(true)
            HStack(spacing: 0) {
                if let before { Text(before).kitType(.text).foregroundStyle(Kit.muted).accessibilityHidden(true) }
                TextField("", text: text).kitType(.text, 550).foregroundStyle(Kit.ink).tint(Kit.ink).focused($field, equals: f).accessibilityLabel(title)
            }
            .frame(minHeight: 44)
        }
        .padding(.top, Spacing.x12).overlay(alignment: .bottom) { Hairline() }
        .contentShape(.rect).onTapGesture { field = f }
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

    var body: some View {
        HeroPage(title: "Friends", subtitle: social.me.map { "You are @\($0.handle)" } ?? "") {
            VStack(alignment: .leading, spacing: 0) {
                if social.signedIn { page } else {
                    Text("Plan with friends, and talk about it in one place.").kitType(.text).foregroundStyle(Kit.muted)
                    KitButton(text: "Sign in") { editing = true }.padding(.top, Spacing.x24)
                }
            }
        }
        .task { while !Task.isCancelled { await social.refresh(); try? await Task.sleep(for: .seconds(15)) } }
        .kitSheet(isPresented: $editing) { Introduction() }
        .confirmationDialog(about?.name ?? "", isPresented: Binding { about != nil } set: { if !$0 { about = nil } }, titleVisibility: .visible, presenting: about) { p in
            Button("Remove friend") { attempt { try await social.remove(p) } }
            Button("Report") { attempt { try await social.report(person: p, reason: "Reported from Friends"); told = true } }
            Button("Block", role: .destructive) { attempt { try await social.block(p) } }
        }
        .alert("Thank you. Your report was sent.", isPresented: $told) { Button("OK") {} }
    }

    @ViewBuilder private var page: some View {
        KitField(text: $search, prompt: "Add by username") { look() }.textInputAutocapitalization(.never).autocorrectionDisabled()
        if let problem = attempt.problem { Text(problem).kitType(.secondary).foregroundStyle(Kit.ink).padding(.top, Spacing.x12) }
        if none { Text("Nobody has that username.").kitType(.secondary).foregroundStyle(Kit.muted).padding(.top, Spacing.x12) }
        if let found {
            row(found) {
                if found.id == social.me?.id { Text("You").kitType(.text).foregroundStyle(Kit.muted) }
                else if social.friends.contains { $0.id == found.id } { Text("Friends").kitType(.text).foregroundStyle(Kit.muted) }
                else if asked.contains(found.id) { Text("Asked").kitType(.text).foregroundStyle(Kit.muted) }
                else { KitButton(text: "Add", style: .quiet) { attempt { try await social.ask(found); asked.insert(found.id) } } }
            }
            .padding(.top, Spacing.x8)
        }
        if !social.asking.isEmpty {
            heading("Asking to be friends")
            ForEach(social.asking) { f in
                if let p = f.from {
                    row(p) {
                        HStack(spacing: Spacing.x16) {
                            KitButton(text: "No", style: .quiet) { attempt { try await social.remove(p) } }.accessibilityLabel("Say no to \(p.name)")
                            KitButton(text: "Accept", style: .quiet) { attempt { try await social.accept(f) } }.accessibilityLabel("Accept \(p.name)")
                        }
                    }
                }
            }
        }
        heading("Your friends")
        if social.friends.isEmpty { Text("None yet. Tell a friend your username, or type theirs above.").kitType(.text).foregroundStyle(Kit.muted) }
        ForEach(social.friends) { p in
            row(p, opens: true) {
                Button { about = p } label: { Image(systemName: "ellipsis").font(Kit.inter(17, 500)).foregroundStyle(Kit.ink).frame(width: 44, height: 44).contentShape([.interaction, .accessibility], .rect) }
                    .buttonStyle(Pressed()).accessibilityLabel("More for \(p.name)")
            }
        }
        if !social.blocked.isEmpty {
            heading("Blocked")
            ForEach(social.blocked) { p in row(p) { KitButton(text: "Unblock", style: .quiet) { attempt { try await social.unblock(p) } } } }
        }
        KitButton(text: "Edit your profile", style: .quiet) { editing = true }.padding(.top, Spacing.x24)
    }

    private func heading(_ s: String) -> some View { Text(s).kitType(.heading).foregroundStyle(Kit.ink).padding(.top, Spacing.section).padding(.bottom, Spacing.x8).accessibilityAddTraits(.isHeader) }
    private func row(_ p: Profile, opens: Bool = false, @ViewBuilder _ end: () -> some View) -> some View {
        let who = HStack(spacing: Spacing.x12) {
            Avatar(p)
            VStack(alignment: .leading, spacing: 0) {
                Text(p.name).kitType(.text, 550).foregroundStyle(Kit.ink)
                Text("@\(p.handle)").kitType(.secondary).foregroundStyle(Kit.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape([.interaction, .accessibility], .rect)
        return HStack(spacing: Spacing.x12) {
            if opens { NavigationLink { FriendPage(profile: p) } label: { who }.buttonStyle(Pressed()) } else { who }
            end()
        }
        .frame(minHeight: 66).overlay(alignment: .bottom) { Hairline() }
    }
    private func look() { attempt { none = false; found = nil; found = try await social.find(search); none = found == nil } }
}

/// Two letters in a circle, in rows and beside messages.
struct Initials: View {
    var name: String, size: CGFloat = 40
    var body: some View {
        Text(Person(id: "", name: name).initials).font(Kit.inter(size * 0.35, 600)).lineLimit(1).minimumScaleFactor(0.4).foregroundStyle(Kit.ink)
            .frame(width: size, height: size).background(Kit.control, in: .circle).accessibilityHidden(true)
    }
}

/// A plan's chat.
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
                if all.isEmpty { Text("Say something about the plan. Everyone who is in can read it.").kitType(.text).foregroundStyle(Kit.muted).padding(.top, Spacing.x24) }
                ForEach(Array(all.enumerated()), id: \.element.id) { i, m in bubble(m, after: i > 0 ? all[i - 1] : nil) }
            }
            .padding(.horizontal, Kit.margin).padding(.vertical, Spacing.x16)
        }
        .defaultScrollAnchor(all.isEmpty ? .top : .bottom)
        .scrollDismissesKeyboard(.interactively)
        .scrollEdgeEffectHidden(true, for: .all)
        .safeAreaInset(edge: .top, spacing: 0) { top }
        .safeAreaInset(edge: .bottom, spacing: 0) { write }
        .background(Kit.paper)
        .toolbarVisibility(.hidden, for: .navigationBar)
        // Two and a half seconds apart while the chat is open; the server allows it, and a phone in a pocket asks nothing.
        .task(id: phase) { while !Task.isCancelled, phase == .active { await social.read(plan.id); if !Task.isCancelled { social.seen(plan.id) }; try? await Task.sleep(for: .seconds(2.5)) } }
        .task(id: phase) { while !Task.isCancelled, phase == .active { try? await Task.sleep(for: .seconds(20)); await social.refresh() } }
        .onChange(of: all.count, initial: true) { if phase == .active { social.seen(plan.id) } }
        .confirmationDialog("This message", isPresented: Binding { about != nil } set: { if !$0 { about = nil } }, presenting: about) { m in
            let who = person(m)
            Button("Report message") { attempt { try await social.report(message: m, reason: "Reported from chat"); told = "Thank you. Your report was sent." } }
            if let who { Button("Block \(who.name)", role: .destructive) { attempt {
                try await social.block(who)
                left = who.id == plan.owner
                told = left ? "\(who.name) is blocked, and you have left the plan." : social.hosts(plan) ? "\(who.name) is blocked and out of the plan." : "You will not see \(who.name)’s messages any more."
            } } }
        }
        .alert(told ?? attempt.problem ?? "", isPresented: Binding { told != nil || attempt.problem != nil } set: { if !$0 { told = nil; attempt.problem = nil } }) { Button("OK") { if left { dismiss() } } }
    }

    private func person(_ m: ChatMessage) -> Profile? { now.plan_members.first { $0.user_id == m.sender }?.profiles }

    private var top: some View {
        HStack(spacing: Spacing.x8) {
            Button { dismiss() } label: { Image(systemName: "chevron.left") }.buttonStyle(Circled(folded: 1)).accessibilityLabel("Back")
            VStack(spacing: 0) {
                Text(now.details.placeName).kitType(.text, 600).foregroundStyle(Kit.ink).lineLimit(1).accessibilityAddTraits(.isHeader)
                Text(names).kitType(.secondary).foregroundStyle(Kit.muted).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, Kit.margin).padding(.vertical, Spacing.x8)
        .background { Kit.paper.ignoresSafeArea(edges: .top) }
        .overlay(alignment: .bottom) { Hairline() }
    }
    /// "Maya, Eli and you".
    private var names: String {
        let others = now.coming.filter { $0.user_id != social.me?.id }.map { $0.name.split(separator: " ").first.map(String.init) ?? $0.name }
        return others.isEmpty ? "Only you so far" : (others + ["you"]).formatted(.list(type: .and))
    }

    private func bubble(_ m: ChatMessage, after before: ChatMessage?) -> some View {
        let mine = m.sender == social.me?.id, long = before.map { m.created_at.timeIntervalSince($0.created_at) > 3_600 } ?? true
        let same = before?.sender == m.sender && !long, sent = !social.waiting.contains { $0.id == m.id }, failed = social.failed.contains(m.id)
        let name = now.plan_members.first { $0.user_id == m.sender }?.name ?? "Someone"
        return VStack(alignment: mine ? .trailing : .leading, spacing: Spacing.x4) {
            if long {
                Text(m.created_at.formatted(Calendar.current.isDateInToday(m.created_at) ? .dateTime.hour().minute() : .dateTime.weekday(.wide).hour().minute()))
                    .kitType(.fine).foregroundStyle(Kit.muted).frame(maxWidth: .infinity).padding(.vertical, Spacing.x12)
            }
            if !mine, !same { Text(name).kitType(.fine).foregroundStyle(Kit.muted).padding(.leading, Spacing.x16) }
            Bubble(text: Kindness.mild(m.body), mine: mine)
                .opacity(sent || failed ? 1 : 0.6)
                .onLongPressGesture { if !mine { Haptics.play(.click); about = m } }
                .accessibilityElement(children: .ignore).accessibilityLabel("\(mine ? "You" : name): \(Kindness.mild(m.body))")
                .accessibilityAction(named: "Report or block") { if !mine { about = m } }
            if failed {
                HStack(spacing: Spacing.x16) {
                    Text("Not sent").foregroundStyle(Kit.muted)
                    Button("Try again") { Task { await social.post(m) } }.frame(minHeight: 44)
                    Button("Delete") { social.drop(m) }.frame(minHeight: 44)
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
            TextField("", text: $text, prompt: Text("Message").foregroundStyle(Kit.muted), axis: .vertical)
                .kitType(.text).foregroundStyle(Kit.ink).tint(Kit.ink).lineLimit(1...5).focused($typing).accessibilityLabel("Message")
                .padding(.vertical, Spacing.x12)
            Button {
                let said = text; text = ""; Haptics.play(.click)
                Task { await social.say(said, in: plan.id) }
            } label: {
                Image(systemName: "arrow.up").font(Kit.headline).foregroundStyle(Kit.ink.opacity(empty ? 0.3 : 1)).frame(width: 44, height: 48).contentShape([.interaction, .accessibility], .rect)
            }
            .buttonStyle(Pressed()).disabled(empty).accessibilityLabel("Send")
        }
        .padding(.leading, Spacing.x16).padding(.trailing, Spacing.x4)
        .overlay { RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Kit.line) }
        .contentShape(.rect).onTapGesture { typing = true }
        .padding(.horizontal, Kit.margin).padding(.vertical, Spacing.x8)
        .background { Kit.paper.ignoresSafeArea(edges: .bottom) }
    }
    private var empty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// In, maybe or can't, for a plan someone asked you to.
struct AnswerRow: View {
    @Environment(Social.self) private var social
    var plan: SharedPlan
    var answered: (Member.Answer) -> Void = { _ in }
    @State private var attempt = Try()
    /// After a no the server hides the plan, so the answer is kept here too.
    @State private var said: Member.Answer?
    var body: some View {
        let now = said ?? plan.answer(of: social.me?.id)
        VStack(alignment: .leading, spacing: Spacing.x8) {
            HRow {
                HStack(spacing: Spacing.x8) {
                    ForEach([(Member.Answer.yes, "I’m in"), (.maybe, "Maybe"), (.no, "Can’t")], id: \.0) { a, word in
                        KitChip(text: word, on: now == a) { Haptics.play(.click); attempt { try await social.answer(a, to: plan); said = a; answered(a) } }
                    }
                }
            }
            if let p = attempt.problem { Text(p).kitType(.secondary).foregroundStyle(Kit.ink) }
        }
        .disabled(attempt.busy)
    }
}

/// Opens an invitation: from a link, or from a code typed here.
struct JoinSheet: View {
    @Environment(Social.self) private var social
    @Environment(\.dismiss) private var dismiss
    @State var text = ""
    @State private var plan: SharedPlan?
    @State private var attempt = Try()
    @State private var naming = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x16) {
                if let plan {
                    Text(social.hosts(plan) ? "This is your plan" : "\(plan.host?.name ?? "A friend") asked you along").kitTitle(30).foregroundStyle(Kit.ink)
                    PlanWords(plan: plan.details)
                    if !social.hosts(plan) { AnswerRow(plan: social.plans.first { $0.id == plan.id } ?? plan) }
                } else {
                    Text("Join a plan").kitTitle(30).foregroundStyle(Kit.ink)
                    Text("Paste the link or the code from the message.").kitType(.text).foregroundStyle(Kit.muted)
                    TextField("", text: $text, prompt: Text("Link or code").foregroundStyle(Kit.muted)).kitType(.text).foregroundStyle(Kit.ink).tint(Kit.ink)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.go).onSubmit(open).accessibilityLabel("Link or code")
                        .frame(minHeight: 56).overlay(alignment: .bottom) { Hairline() }
                    if let p = attempt.problem { Text(p).kitType(.secondary).foregroundStyle(Kit.ink) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(Kit.margin).padding(.top, Spacing.x16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .actionBar { EmptyView() } main: {
            if plan != nil { KitButton(text: "Done") { dismiss() } }
            else if attempt.busy { KitWaiting(text: "Opening the plan") }
            else { KitButton(text: "Open", enabled: !text.isEmpty, action: open) }
        }
        .onAppear { if !text.isEmpty { open() } }
        .kitSheet(isPresented: $naming) { Introduction { ok in if ok { open() } } }
    }
    private func open() {
        attempt {
            guard let code = Social.code(in: text) else { throw SocialError(words: "That is not a Cursive link or code.") }
            guard social.signedIn else { naming = true; return }
            guard let p = try await social.open(code) else { throw SocialError(words: "This invitation is over, or the link was changed.") }
            plan = p
        }
    }
}

/// A plan in three lines: the place, when, and the time left.
struct PlanWords: View {
    var plan: Plan
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x4) {
            Text(plan.placeName).kitType(.heading).foregroundStyle(Kit.ink)
            Text("\(plan.momentName) · \(plan.moment.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().hour().minute()))").kitType(.text).foregroundStyle(Kit.muted)
            TimelineView(.countdown(to: plan.moment)) { t in Text(Plan.countdown(to: plan.moment, now: t.date)) }
                .kitType(.text).foregroundStyle(Kit.ink).accessibilityIdentifier("countdown")
        }
    }
}

/// The way into a plan's chat: the last thing said, and how much is new.
struct ChatLine: View {
    @Environment(Social.self) private var social
    var plan: SharedPlan
    var body: some View {
        let last = social.messages(plan.id).last, new = social.unread(plan.id)
        NavigationLink { ChatPage(plan: plan) } label: {
            HStack(spacing: Spacing.x12) {
                HStack(spacing: -Spacing.x8) {
                    ForEach(plan.coming.filter { $0.user_id != social.me?.id }.prefix(3)) { m in
                        Avatar(m, size: 36).background(Kit.paper, in: .circle).overlay { Circle().strokeBorder(Kit.paper, lineWidth: 2) }
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("Group chat").kitType(.text, 550).foregroundStyle(Kit.ink)
                    Text(last.map { m in "\(m.sender == social.me?.id ? "You" : plan.plan_members.first { $0.user_id == m.sender }?.name.split(separator: " ").first.map(String.init) ?? "Someone"): \(Kindness.mild(m.body))" } ?? "Nothing said yet")
                        .kitType(.secondary, new > 0 ? 550 : 400).foregroundStyle(new > 0 ? Kit.ink : Kit.muted).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if new > 0 { Text("\(new) new").kitType(.secondary, 700).foregroundStyle(Kit.ink) }
                Image(systemName: "chevron.right").font(Kit.inter(15, 500)).foregroundStyle(Kit.ink).accessibilityHidden(true)
            }
            .frame(minHeight: 66).contentShape([.interaction, .accessibility], .rect)
        }
        .buttonStyle(Pressed()).accessibilityIdentifier("chatLine")
    }
}
