import SwiftUI

/// One person, out of a link or a QR code: who they are, and "Add friend". It never adds by itself: a code on a wall is
/// anybody's.
struct AddFriendPage: SamePage {
    /// The username in the link.
    var name: String
    /// Asks the server. A test, or a look at the page, answers by itself.
    var asks = Asks.usual
    /// Told when it is over, where nothing closes it by itself.
    var close: (() -> Void)?
    @Environment(Social.self) private var social
    @Environment(\.dismiss) private var dismiss
    @State private var person: Profile?
    @State private var none = false
    @State private var asked = false
    @State private var looking = Try()
    @State private var adding = Try()
    @State private var naming = false
    nonisolated static func == (a: Self, b: Self) -> Bool { a.name == b.name }

    struct Asks {
        var find: @MainActor (Social, String) async throws -> Profile? = { try await $0.find($1) }
        var ask: @MainActor (Social, Profile) async throws -> Void = { try await $0.ask($1) }
        @MainActor static var usual: Asks {
            #if DEBUG
            if Dump.args.contains("-social") { return acted }
            #endif
            return Asks()
        }
        #if DEBUG
        /// The people of the made-up account and one more, and no server.
        private static let acted = Asks(find: { social, name in
            let all = [social.me].compactMap { $0 } + social.friends + social.asking.compactMap(\.from) + [Profile(id: UUID(), handle: "lenaruiz", name: "Lena Ruiz")]
            try await Task.sleep(for: .seconds(0.4)); return all.first { $0.handle == name }
        }, ask: { _, _ in try await Task.sleep(for: .seconds(0.4)) })
        #endif
    }
    /// What they are to you.
    enum Bond: Equatable { case you, friends, asked, asksYou, stranger
        /// `asked`: here, a moment ago.
        static func of(_ p: Profile, me: UUID?, among all: [Social.Friendship], asked: Bool) -> Bond {
            let ours = all.filter { $0.requester == p.id || $0.addressee == p.id }
            return p.id == me ? .you : ours.contains { $0.status == "accepted" } ? .friends : asked ? .asked
                : ours.contains { $0.requester == p.id && $0.status == "pending" } ? .asksYou : ours.contains { $0.requester == me && $0.status == "pending" } ? .asked : .stranger
        }
        var words: String? { switch self { case .you: tr("This is you"); case .friends: tr("You are friends"); case .asked: tr("Asked"); default: nil } }
    }

    var body: some View {
        let bond = person.map { Bond.of($0, me: social.me?.id, among: social.friendships, asked: asked) }
        ScenePage(tall: 520) { SkyGround() } signs: { RoundSign("xmark", tr("Close"), action: end); Spacer(minLength: 0) } content: {
            VStack(spacing: 0) {
                if let person {
                    Avatar(person, size: 120)
                    PageTitle(person.name).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).padding(.top, Spacing.x24)
                    // A name and a photo can be anybody's: the username is theirs alone.
                    Text(verbatim: "@\(person.handle)").kitType(.text).foregroundStyle(Kit.soft).padding(.top, Spacing.x4)
                    if let words = bond?.words ?? (bond == .asksYou ? tr("\(person.name) asked to be friends") : nil) { Whole(words).kitType(.text, 600).multilineTextAlignment(.center).padding(.top, Spacing.x16) }
                    if let problem = adding.problem { Whole(problem).kitType(.secondary).multilineTextAlignment(.center).padding(.top, Spacing.x16) }
                } else {
                    PageTitle("@\(name)").multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    if let words { Whole(words).kitType(.text).foregroundStyle(Kit.soft).multilineTextAlignment(.center).padding(.top, Spacing.x8) }
                }
            }
            .foregroundStyle(Kit.ink).frame(maxWidth: .infinity).padding(.horizontal, Kit.margin).padding(.top, Spacing.x24).padding(.bottom, Spacing.x24)
        }
        .actionBar { EmptyView() } main: {
            if person != nil {
                if bond == .stranger || bond == .asksYou { KitButton(text: bond == .asksYou ? tr("Accept") : tr("Add friend"), busy: adding.busy, action: add) } else { KitButton(text: tr("Done"), action: end) }
            }
            else if !social.signedIn { KitButton(text: tr("Sign in")) { naming = true } }
            else if none { KitButton(text: tr("Done"), action: end) }
            else if looking.problem != nil { KitButton(text: tr("Try again"), action: look) }
            else { KitWaiting(text: tr("One moment…")) }
        }
        .task(id: social.me?.id) { look() }
        .kitSheet(isPresented: $naming) { Introduction() }
    }
    private var words: String? {
        !social.signedIn ? tr("Sign in to share plans and chat. Your friends stay with you on any phone.") : none ? tr("Nobody has that username.") : looking.problem
    }
    private func end() { if let close { close() } else { dismiss() } }
    private func look() {
        guard social.signedIn, person == nil else { return }
        looking {
            none = false; person = try await asks.find(social, name); none = person == nil
            AccessibilityNotification.Announcement(person?.name ?? tr("Nobody has that username.")).post()
        }
    }
    private func add() {
        guard let person else { return }
        adding { try await asks.ask(social, person); asked = true; Haptics.play(.stitch); AccessibilityNotification.Announcement(tr("Asked")).post() }
    }
}

/// Opens a person's page from their link, over whatever is on the screen and without closing it. Around the whole app.
struct OpensFriends: ViewModifier {
    @Environment(Store.self) private var store
    @Environment(Tracker.self) private var tracker
    @Environment(SkyAlerts.self) private var alerts
    @Environment(Social.self) private var social
    @Environment(Lock.self) private var lock
    @Environment(HealthImport.self) private var past
    @Environment(\.modelContext) private var context
    @AppStorage("languageChosen") private var chosen = false
    /// Tapped, and not shown yet.
    @State private var next: String?
    /// Shown over the app's own pages, or over something that is open: there SwiftUI shows nothing more from here.
    @State private var person: Person?
    @State private var over: UIViewController?
    /// An invitation that came while a person was shown.
    @State private var invited: String?
    private struct Person: Identifiable { var id: String }
    private let now = TongueNow.shared

    /// The very first page asks for the language, and an outing cut off in the middle asks what is to become of it. What
    /// was tapped opens right after.
    private var early: Bool {
        if tracker.unfinished != nil, !tracker.resumeWhenOpen { return true }
        #if DEBUG
        guard Dump.byHand else { return false }
        #endif
        return !chosen && tracker.live == nil
    }

    func body(content: Content) -> some View {
        content
            // Any other link opens its own page, which needs the room.
            .onOpenURL { url in if let name = FriendLink.handle(in: url) { next = name } else if url.host() != "join" { clear() } }
            .task(id: early ? nil : next) {
                guard !early, let name = next else { return }
                // A page on its way in or out, or a question that is up, comes first.
                for _ in 0..<120 { if show(name) { break }; try? await Task.sleep(for: .seconds(0.25)); if Task.isCancelled { return } }
                next = nil
            }
            .sheet(item: $person) { if let invited { self.invited = nil; social.code = invited } } content: { AddFriendPage(name: $0.id).modifier(Spoken(code: now.code)).presentationDragIndicator(.visible) }
            // So does a message that was tapped, a workout asked for with Siri, and an invitation.
            .onChange(of: alerts.tapped?.id) { if alerts.tapped != nil { clear() } }
            .onChange(of: social.tapped) { if social.tapped != nil { clear() } }
            .onChange(of: Asked.shared.workout != nil) { if Asked.shared.workout != nil { clear() } }
            .onChange(of: social.code) { _, code in if let code { if person != nil { invited = code; social.code = nil }; clear() } }
    }
    private func clear() { person = nil; over?.presentingViewController?.dismiss(animated: false); over = nil }

    /// False: not now, ask again in a moment.
    private func show(_ name: String) -> Bool {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
        guard let root = scene?.windows.first(where: { $0.windowLevel == .normal && !$0.isHidden })?.rootViewController else { return false }
        var top = root
        while let page = top.presentedViewController { top = page }
        guard !(top is UIAlertController), !top.isBeingPresented, !top.isBeingDismissed, top.transitionCoordinator == nil else { return false }
        // A second link takes the place of the first.
        if person != nil || over?.presentingViewController != nil { clear(); return false }
        if top === root { person = Person(id: name); return true }
        let new = UIHostingController(rootView: AnyView(EmptyView()))
        new.rootView = AnyView(AddFriendPage(name: name) { [weak new] in new?.presentingViewController?.dismiss(animated: true) }
            .modifier(Spoken(code: now.code)).environment(store).environment(tracker).environment(alerts).environment(social).environment(lock).environment(past)
            .environment(\.modelContext, context).tint(Kit.ink).tracking(TextStyle.text.size * TextStyle.text.tracking))
        new.sheetPresentationController?.prefersGrabberVisible = true
        top.present(new, animated: true); over = new
        return true
    }
}
