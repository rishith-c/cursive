import Contacts
import ContactsUI
import MessageUI
import SwiftUI

/// Who is coming. Friends are picked from contacts and invited in Messages; the person taps Send.
struct WhosIn: View {
    @Environment(Store.self) private var store
    var plan: Plan
    @State private var going = true
    @State private var friends: [Friend] = []
    @State private var picking = false
    @State private var composing = false
    @State private var paywall = false
    @State private var note: String?

    struct Friend: Identifiable, Hashable { var id: String; var name: String; var phone: String? }

    var body: some View {
        HeroPage(shot: plan.shot, title: "Who's in?", subtitle: "\(plan.placeName) · \(plan.moment.formatted(.dateTime.weekday(.wide).month().day()))", height: 380) {
            VStack(alignment: .leading, spacing: Kit.gap) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(plan.momentName) at \(plan.placeName)").font(Kit.headline).foregroundStyle(Kit.ink)
                    if let leave = plan.leave {
                        Text("Leave at \(leave.formatted(date: .omitted, time: .shortened))" + (plan.driveMinutes.map { " · \($0) min drive" } ?? ""))
                            .font(Kit.small).foregroundStyle(Kit.muted)
                    }
                    KitChoice(options: [(true, "In"), (false, "Out")], selection: $going)
                }
                .padding(Kit.gap).background(Kit.surface, in: .rect(cornerRadius: Kit.radius)).overlay(RoundedRectangle(cornerRadius: Kit.radius).strokeBorder(Kit.line))
                HStack {
                    Text("Friends").kitTitle(24).foregroundStyle(Kit.ink)
                    Spacer()
                    Button { picking = true } label: { Label("Add", systemImage: "plus").font(Kit.small.weight(.semibold)).foregroundStyle(Kit.ink) }.buttonStyle(Pressed())
                }
                if friends.isEmpty { Text("Add friends from your contacts.").font(Kit.body).foregroundStyle(Kit.muted) }
                ForEach(friends) { f in
                    HStack(spacing: 12) {
                        Text(f.name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined())
                            .font(Kit.small.weight(.semibold)).foregroundStyle(Kit.ink).frame(width: 36, height: 36).background(Kit.control, in: .circle)
                        Text(f.name).font(Kit.body).foregroundStyle(Kit.ink)
                        Spacer()
                        Text("Invited").font(Kit.small).foregroundStyle(Kit.muted)
                    }
                }
                if let limit = FreeTier.people(pro: store.pro) { Text("Free plans are for \(limit) people, you included.").font(Kit.tiny).foregroundStyle(Kit.muted) }
                if let note { Text(note).font(Kit.small).foregroundStyle(Kit.muted) }
                KitButton(text: "Invite in Messages", icon: "message") { send() }.padding(.top, 12)
            }
        }
        .sheet(isPresented: $picking) { ContactPicker { picked in add(picked) }.ignoresSafeArea() }
        .sheet(isPresented: $composing) { Composer(recipients: friends.compactMap(\.phone), body: plan.message).ignoresSafeArea() }
        .kitSheet(isPresented: $paywall) { Paywall() }
    }

    private func add(_ picked: [Friend]) {
        var all = friends
        for f in picked where !all.contains(f) { all.append(f) }
        if let limit = FreeTier.people(pro: store.pro), all.count + 1 > limit {
            all = Array(all.prefix(limit - 1)); paywall = true
        }
        friends = all
    }

    private func send() {
        guard !friends.isEmpty else { picking = true; return }
        if MFMessageComposeViewController.canSendText() { composing = true }
        else { note = "Messages is not available on this device. On an iPhone this opens Messages with your friends added." }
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
