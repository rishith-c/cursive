import Contacts
import ContactsUI
import MessageUI
import SwiftUI

/// Screen 15, Invite: friends as faces to tap, plus Messages and a link. Main action: Send.
/// On Send a stub flies to each chosen face, then Messages opens with them filled in; the person taps Send there.
struct WhosIn: View {
    @Environment(Store.self) private var store
    @Environment(Social.self) private var social
    var plan: Plan
    /// Set when the invite comes straight after making the plan: the ticket is then one tap away.
    var finder: Finder?
    @State private var ticket = false
    @State private var friends: [Friend] = []
    @State private var chosen: Set<String> = []
    @State private var sent: Set<String> = []
    @State private var picking = false
    @State private var composing = false
    @State private var paywall = false
    @State private var note: String?
    @Environment(\.accessibilityReduceMotion) private var still

    struct Friend: Identifiable, Hashable { var id: String; var name: String; var phone: String?; /** Set for a friend on Cursive, who is asked in the app itself. */ var account: UUID? }
    /// What the person was doing when an account was asked for.
    private enum Way { case send, messages, link }
    @State private var next: Way?
    @State private var naming = false
    @State private var sharing = false
    @State private var busy = false
    /// The words to send; with the link once the plan is on the server.
    @State private var words = ""

    var body: some View {
        HeroPage(shot: plan.shot, title: "Who's in?", subtitle: "\(plan.momentName) · \(plan.moment.formatted(.dateTime.weekday(.wide).month().day()))", height: 340) {
            VStack(alignment: .leading, spacing: 24) {
                Text(friends.isEmpty ? "Add friends from your contacts, or send the link to anyone. Everyone who joins is in the plan’s chat." : "Tap a face to add them or leave them out.")
                    .kitType(.text).foregroundStyle(Kit.muted)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 12)], alignment: .leading, spacing: 16) {
                    ForEach(friends) { f in face(f) }
                    Button { picking = true } label: { Face.add }.buttonStyle(Pressed()).accessibilityLabel("Add friends from contacts")
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.x32) { sendWays }
                    VStack(alignment: .leading, spacing: 0) { sendWays }
                }
                if let limit = FreeTier.people(pro: store.pro) { Text("Free plans are for \(limit) people, you included.").kitType(.fine).foregroundStyle(Kit.muted) }
                if let note { Text(note).kitType(.secondary).foregroundStyle(Kit.muted) }
            }
        }
        .actionBar {
            if finder != nil { KitButton(text: "Ticket", icon: "ticket", style: .quiet) { ticket = true } }
            else { Text(chosen.isEmpty ? "No one yet" : "\(chosen.count) friend\(chosen.count == 1 ? "" : "s")").font(Kit.inter(15, 500)).foregroundStyle(Kit.muted) }
        } main: {
                if busy { KitWaiting(text: "Asking your friends") } else { KitButton(text: "Send") { send() } }
        }
        .sheet(isPresented: $picking) { ContactPicker { picked in add(picked) }.ignoresSafeArea() }
        .sheet(isPresented: $composing) { Composer(recipients: friends.filter { chosen.contains($0.id) }.compactMap(\.phone), body: words).ignoresSafeArea() }
        .sheet(isPresented: $sharing) { ShareSheet(items: [words]).presentationDetents([.medium, .large]) }
        // Without an account the plan still goes out, as plain words.
        .kitSheet(isPresented: $naming, onDismiss: { if let n = next { next = nil; go(n) } }) { Introduction() }
        .kitSheet(isPresented: $paywall) { Paywall(shot: plan.shot) }
        .onChange(of: sent.count) { old, new in if new > old { Haptics.play(.thud) } }
        .navigationDestination(isPresented: $ticket) { if let finder { PlanView(plan: plan, finder: finder) } }
        .onAppear {
            if friends.isEmpty { friends = plan.crew.map { Friend(id: $0.id, name: $0.name, phone: $0.phone) }; chosen = Set(friends.map(\.id)) }
            // The server lets only the host ask friends in the app; a guest sends the link.
            if social.shared(plan).map(social.hosts) ?? true { for f in social.friends where !friends.contains(where: { $0.account == f.id }) { friends.append(Friend(id: f.id.uuidString, name: f.name, account: f.id)) } }
            #if DEBUG
            if Dump.screen == "ticket", finder != nil { ticket = true }
            if Dump.screen == "invite", friends.isEmpty {
                friends = [Friend(id: "a", name: "Maya Lin", phone: nil), Friend(id: "b", name: "Theo Park", phone: nil), Friend(id: "c", name: "Sam Ortiz", phone: nil)]
                chosen = ["a", "b"]
            }
            #endif
        }
    }

    /// Messages and the link, side by side or stacked when the text is large.
    @ViewBuilder private var sendWays: some View {
        KitButton(text: "Messages", icon: "message", style: .quiet) { start(.messages) }
        KitButton(text: "Share link", icon: "square.and.arrow.up", style: .quiet) { start(.link) }
    }

    private func face(_ f: Friend) -> some View {
        let on = chosen.contains(f.id)
        return Button { if on { chosen.remove(f.id) } else { chosen.insert(f.id) } } label: {
            Face(text: Person(id: f.id, name: f.name).initials, caption: f.name.split(separator: " ").first.map(String.init))
                .overlay(alignment: .top) {
                    Circle().strokeBorder(on ? Kit.ink : .clear, lineWidth: 2).frame(width: 56, height: 56).offset(y: -2)
                }
                .overlay(alignment: .topTrailing) {
                    // The stub that flew here on Send.
                    Stub().frame(width: 26, height: 18).offset(x: 4, y: sent.contains(f.id) ? -2 : 380)
                        .opacity(sent.contains(f.id) ? 1 : 0).accessibilityHidden(true)
                }
                .opacity(on ? 1 : 0.45)
        }
        .buttonStyle(Pressed())
        .accessibilityLabel(f.name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func add(_ picked: [Friend]) {
        var all = friends
        for f in picked where !all.contains(f) { all.append(f); chosen.insert(f.id) }
        if let limit = FreeTier.people(pro: store.pro), all.count + 1 > limit {
            all = Array(all.prefix(limit - 1)); chosen = chosen.intersection(all.map(\.id)); paywall = true
        }
        friends = all
    }

    private func send() {
        guard !chosen.isEmpty else { picking = true; return }
        let ids = friends.map(\.id).filter(chosen.contains)
        for (i, id) in ids.enumerated() {
            withAnimation(still ? .easeInOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.8).delay(Double(i) * 0.08)) { _ = sent.insert(id) }
        }
        Task { try? await Task.sleep(for: .seconds(still ? 0.2 : 0.7)); start(.send) }
    }

    private func start(_ way: Way) { if social.signedIn { go(way) } else { next = way; naming = true } }

    /// Puts the plan on the server for its link and chat, asks the friends who are on Cursive, then opens Messages or the
    /// share sheet. When the server cannot be had, the plan goes out as plain words, and the page says so.
    private func go(_ way: Way) {
        guard !busy else { return }
        busy = true; note = nil; words = plan.message
        Task {
            defer { busy = false }
            let accounts = friends.filter { chosen.contains($0.id) }.compactMap(\.account), phones = friends.contains { chosen.contains($0.id) && $0.account == nil }
            if social.signedIn {
                do {
                    let shared = try await social.share(plan)
                    words = plan.message(code: shared.invite_code)
                    if way == .send, !accounts.isEmpty { note = try await social.invite(accounts, to: shared) > 0 ? "Asked. They see it under Plans." : "They were asked before. Their answers are on the ticket." }
                } catch {
                    note = (error as? SocialError ?? .server).words
                    if way == .send, !phones { return }
                }
            }
            switch way {
            case .link: sharing = true
            case .messages: messages()
            case .send: if phones { messages() }
            }
        }
    }

    private func messages() {
        if MFMessageComposeViewController.canSendText() { composing = true }
        else { note = "Text messages are not set up here. Share link sends the plan another way." }
    }
}

/// A small torn-off ticket stub.
struct Stub: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 4).fill(Kit.ink)
            .overlay(Rectangle().fill(Kit.paper.opacity(0.7)).frame(width: 1).padding(.vertical, 4).offset(x: -5))
            .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
            .accessibilityHidden(true)
    }
}

/// The system contact picker. It needs no Contacts permission: only the picked people are shared with the app.
struct ContactPicker: UIViewControllerRepresentable {
    var done: ([WhosIn.Friend]) -> Void
    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
        picker.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0")
        return picker
    }
    func updateUIViewController(_ controller: CNContactPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(done: done) }
    final class Coordinator: NSObject, CNContactPickerDelegate {
        let done: ([WhosIn.Friend]) -> Void
        init(done: @escaping ([WhosIn.Friend]) -> Void) { self.done = done }
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contacts: [CNContact]) {
            done(contacts.map { c in
                WhosIn.Friend(id: c.identifier, name: CNContactFormatter.string(from: c, style: .fullName) ?? "Friend", phone: c.phoneNumbers.first?.value.stringValue)
            })
        }
    }
}

/// Messages with the friends and the plan filled in. The person taps Send; an app cannot send by itself.
struct Composer: UIViewControllerRepresentable {
    var recipients: [String]
    var body: String
    @Environment(\.dismiss) private var dismiss
    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let c = MFMessageComposeViewController()
        c.recipients = recipients; c.body = body; c.messageComposeDelegate = context.coordinator
        return c
    }
    func updateUIViewController(_ controller: MFMessageComposeViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(dismiss: { dismiss() }) }
    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let dismiss: () -> Void
        init(dismiss: @escaping () -> Void) { self.dismiss = dismiss }
        func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) { dismiss() }
    }
}
