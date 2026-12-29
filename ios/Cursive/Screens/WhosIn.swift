import Contacts
import ContactsUI
import MessageUI
import SwiftUI

/// Who to ask along: friends as faces to tap, or anyone by Messages or a link. Main action: Send.
/// On Send the checks turn into paper planes, then Messages opens with them filled in; the person taps Send there.
struct WhosIn: View {
    @Environment(Social.self) private var social
    var plan: Plan
    @State private var friends: [Friend] = []
    @State private var chosen: Set<String> = []
    @State private var sent: Set<String> = []
    @State private var picking = false
    @State private var composing = false
    @State private var note: String?
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type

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
        PaperPage(title: tr("Invite friends"), under: "\(plan.placeName) · \(PlanWords.when(plan))") {
            if !friends.isEmpty {
                LazyVGrid(columns: type.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 76), spacing: Spacing.x8)], alignment: .leading, spacing: Spacing.x16) { ForEach(friends) { face($0) } }
                    .padding(.bottom, Spacing.x24)
                Hairline()
            }
            SignTiles {
                SignTile("person.crop.circle.badge.plus", tr("Contacts")) { picking = true }.accessibilityLabel(tr("Add friends from contacts"))
                SignTile("message", tr("Messages")) { start(.messages) }
                SignTile("link", tr("Share link")) { start(.link) }
            }
            .padding(.vertical, Spacing.x12)
            Hairline()
            Text(tr("They join free."))
                .kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x16)
            if let note { Text(note).kitType(.secondary, 550).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x8) }
        }
        .actionBar { EmptyView() } main: {
            if busy { KitWaiting(text: tr("Asking your friends")) } else { KitButton(text: friends.isEmpty ? tr("Add friends from contacts") : tr("Send"), enabled: !chosen.isEmpty || friends.isEmpty) { send() } }
        }
        .sheet(isPresented: $picking) { ContactPicker { picked in add(picked) }.ignoresSafeArea() }
        .sheet(isPresented: $composing) { Composer(recipients: friends.filter { chosen.contains($0.id) }.compactMap(\.phone), body: words).ignoresSafeArea() }
        .sheet(isPresented: $sharing) { ShareSheet(items: [words]).presentationDetents([.medium, .large]) }
        // Without an account the plan still goes out, as plain words.
        .kitSheet(isPresented: $naming, onDismiss: { if let n = next { next = nil; go(n) } }) { Introduction() }
        .onChange(of: sent.count) { old, new in if new > old { Haptics.play(.thud) } }
        .onAppear {
            if friends.isEmpty { friends = plan.crew.map { Friend(id: $0.id, name: $0.name, phone: $0.phone) }; chosen = Set(friends.map(\.id)) }
            // The server lets only the host ask friends in the app; a guest sends the link.
            if social.shared(plan).map(social.hosts) ?? true { for f in social.friends where !friends.contains(where: { $0.account == f.id }) { friends.append(Friend(id: f.id.uuidString, name: f.name, account: f.id)) } }
            #if DEBUG
            if Dump.screen == "invite", friends.isEmpty {
                friends = [Friend(id: "a", name: "Maya Lin", phone: nil), Friend(id: "b", name: "Theo Park", phone: nil), Friend(id: "c", name: "Sam Ortiz", phone: nil)]
                chosen = ["a", "b"]
            }
            #endif
        }
    }

    private func face(_ f: Friend) -> some View {
        let on = chosen.contains(f.id), large = type.isAccessibilitySize
        return Button { Haptics.play(.tick); if on { chosen.remove(f.id) } else { chosen.insert(f.id) } } label: {
            (large ? AnyLayout(HStackLayout(spacing: Spacing.x16)) : AnyLayout(VStackLayout(spacing: Spacing.x8))) {
                Group { if let p = social.friends.first(where: { $0.id == f.account }) { Avatar(p, size: 56) } else { Initials(name: f.name, size: 56) } }
                    .frame(width: 64, height: 64).overlay { Circle().strokeBorder(on ? Kit.ink : .clear, lineWidth: 2) }
                    .overlay(alignment: .bottomTrailing) { if on { mark(sent.contains(f.id)).transition(.scale(scale: 0.4).combined(with: .opacity)) } }
                Text(large ? f.name : f.name.split(separator: " ").first.map(String.init) ?? f.name).kitType(.fine, on ? 650 : 500).foregroundStyle(on ? Kit.ink : Kit.muted).lineLimit(large ? 2 : 1)
                if large { Spacer(minLength: 0) }
            }
            .frame(maxWidth: .infinity).contentShape([.interaction, .accessibility], .rect)
        }
        .buttonStyle(Pressed()).animation(still ? nil : .spring(response: 0.3, dampingFraction: 0.75), value: on)
        .accessibilityLabel(f.name).accessibilityAddTraits(on ? .isSelected : [])
    }
    /// Chosen, and on Send on its way.
    private func mark(_ gone: Bool) -> some View {
        Image(systemName: gone ? "paperplane.fill" : "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(gone ? Kit.ink : Kit.paper).contentTransition(.symbolEffect(.replace))
            .frame(width: 24, height: 24).background(gone ? Kit.sea : Kit.ink, in: .circle).overlay { Circle().stroke(Kit.paper, lineWidth: 2) }
    }

    private func add(_ picked: [Friend]) {
        var all = friends
        for f in picked where !all.contains(f) { all.append(f); chosen.insert(f.id) }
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
                    if way == .send, !accounts.isEmpty { note = try await social.invite(accounts, to: shared) > 0 ? tr("Asked. They see it under Plans.") : tr("They were asked before. Their answers are on the plan.") }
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
        else { note = tr("Text messages are not set up here. Share link sends the plan another way.") }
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
                WhosIn.Friend(id: c.identifier, name: CNContactFormatter.string(from: c, style: .fullName) ?? tr("Friend"), phone: c.phoneNumbers.first?.value.stringValue)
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
