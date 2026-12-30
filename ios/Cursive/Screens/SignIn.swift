import AuthenticationServices
import SwiftUI

/// Opened by the first thing that needs an account: Apple, Google, or a code to an email address; then the second code of
/// whoever turned that on (`SecondStepPage`), and a name, if they are new.
/// Signed in already, it is the page that changes the name.
struct Introduction: View {
    /// Asked along by a friend, and not paid for.
    var invited = false
    /// Said when it is over: whether there is an account now.
    var done: (Bool) -> Void = { _ in }
    @Environment(Social.self) private var social
    @Environment(\.dismiss) private var dismiss
    @Environment(\.webAuthenticationSession) private var web
    /// The whole app waits here: nothing to close.
    @Environment(\.door) private var gate
    @State private var reading: WordsPage.Page?
    private enum Step { case door, code, second, name }
    @State private var step = Step.door
    @State private var email = ""
    @State private var code = ""
    /// How many of its digits were there a moment ago: one that comes whole goes on by itself.
    @State private var had = 0
    @State private var password = ""
    /// This visit's secret for Apple.
    @State private var nonce = ""
    private var review: Bool { address == Review.email }
    /// What is under way, in words.
    @State private var busy: String?
    @State private var problem: String?
    /// When another code may be asked for.
    @State private var again = Date.distantPast
    @FocusState private var typing: Bool

    var body: some View {
        Group {
            if social.signedIn || step == .name { NamePage { step = .door; email = ""; code = ""; had = 0 } }
            else { door }
        }
        .onDisappear { done(social.signedIn) }
        .task {
            // Signed in before, and closed at the name: that is where it goes on.
            guard !social.signedIn, await social.api.user != nil else { return }
            // No answer is not "new here": the name page would write over an old friend's name.
            do { let known = try await social.known(); if untouched { finish(known) } } catch { if untouched { problem = (error as? SocialError ?? .server).words } }
        }
    }
    /// Nobody has begun to sign in here since the page opened: what is found out late is still about whoever was here.
    private var untouched: Bool { step == .door && busy == nil && email.isEmpty }

    private var address: String { email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    private var looksRight: Bool { address.wholeMatch(of: /[^@\s]+@[^@\s]+\.[^@\s.]{2,}/) != nil }

    private var door: some View {
        Standing {
            VStack(alignment: .leading, spacing: 0) {
                if step == .door {
                    title(gate ? tr("Sign in to Cursive") : invited ? tr("Sign in to reply") : tr("Go with friends"), gate ? tr("Your profile, friends and plans, on any phone.") : invited ? tr("This plan is free for you. The rest of Cursive is for paid members.") : tr("Sign in to share plans and chat. Your friends stay with you on any phone."))
                    SignInWithAppleButton(.continue) { r in nonce = SocialAPI.secret(); r.requestedScopes = [.fullName, .email]; r.nonce = SocialAPI.hashed(nonce); typing = false } onCompletion: { apple($0) }
                        .signInWithAppleButtonStyle(.black).frame(height: Pill.height).clipShape(Pill.shape).disabled(busy != nil).padding(.top, Spacing.x24)
                    Button(action: google) {
                        HStack(spacing: Spacing.x8) { Image("google").resizable().frame(width: 20, height: 20); Text(tr("Continue with Google")) }
                            .font(Kit.inter(17, 550)).foregroundStyle(Kit.ink).padding(.vertical, Spacing.x8)
                            .frame(maxWidth: .infinity, minHeight: Pill.height)
                            .background { Pill.shape.fill(Kit.paper); Pill.shape.strokeBorder(Kit.line) }
                            .contentShape([.interaction, .accessibility], Pill.shape)
                    }
                    .buttonStyle(Pressed()).disabled(busy != nil).padding(.top, Spacing.x8)
                    field("envelope") {
                        TextField("", text: $email, prompt: Text(tr("Or your email")).foregroundStyle(Kit.muted)).keyboardType(.emailAddress).textContentType(.emailAddress).textInputAutocapitalization(.never)
                            .autocorrectionDisabled().submitLabel(.continue).onSubmit { if looksRight { send() } }.accessibilityLabel(tr("Email"))
                    }
                    .padding(.top, Spacing.x8)
                } else if step == .second {
                    title(tr("One more code"), SocialError.second.words)
                    field("number") { CodeField(code: $code) }.padding(.top, Spacing.x24)
                } else if review {
                    title(tr("App Review"), "The password is with the sign-in details in App Store Connect.")
                    field("lock") { SecureField("", text: $password, prompt: Text(tr("Password")).foregroundStyle(Kit.muted)).textContentType(.password).submitLabel(.continue).onSubmit(check).accessibilityLabel(tr("Password")) }.padding(.top, Spacing.x24)
                } else {
                    title(tr("Check your email"), tr("We sent a code to \(address)."))
                    field("number") { CodeField(code: $code) }.padding(.top, Spacing.x24)
                }
                if let problem { Text(problem).kitType(.secondary).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x12).accessibilityIdentifier("socialProblem") }
                if step == .door {
                    Text(.init(tr("By continuing you agree to the [Terms](cursive://terms) and [Privacy](cursive://privacy).")))
                        .kitType(.fine).foregroundStyle(Kit.muted).tint(Kit.ink).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, Spacing.x16)
                        .environment(\.openURL, OpenURLAction { url in reading = WordsPage.Page(rawValue: url.host() ?? ""); return .handled })
                } else if step == .second {
                    // Without the codes and without the key there is only us, who can take the second step off by hand.
                    Text(tr("No code? Use the key you kept, or write to \(Self.help).")).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x16)
                } else if !review {
                    TimelineView(.periodic(from: .now, by: 1)) { t in
                        let left = Int(again.timeIntervalSince(t.date).rounded(.up))
                        if left > 0 { Text(tr("You can ask for another in \(left) s.")).kitType(.secondary).foregroundStyle(Kit.muted).monospacedDigit().frame(minHeight: 44) }
                        else { KitButton(text: tr("Send another code"), style: .quiet, enabled: busy == nil, action: send) }
                    }
                    .padding(.top, Spacing.x8)
                }
            }
        }
        .sheet(item: $reading) { WordsPage(page: $0).presentationBackground(Kit.paper).presentationCornerRadius(Kit.radius + 10) }
        .actionBar {
            if step != .door || !gate {
                KitButton(text: step == .door ? tr("Not now") : step == .second ? tr("Start over") : tr("Change email"), style: .quiet, enabled: busy == nil) {
                    if step == .door { return dismiss() }
                    if step == .second { Task { await social.api.startOver() } }
                    step = .door; code = ""; password = ""; problem = nil
                }
            }
        } main: {
            if let busy { KitWaiting(text: busy) }
            else if step == .door { KitButton(text: review ? tr("Continue") : tr("Email me a code"), enabled: looksRight, action: send) }
            else { KitButton(text: tr("Continue"), enabled: review && step == .code ? !password.isEmpty : code.count >= 6, action: check) }
        }
        .onChange(of: code) { _, c in
            let digits = Social.digits(c, most: step == .second ? 6 : 8)
            guard digits == c else { code = digits; return }
            let whole = had == 0 && c.count >= 6; had = c.count
            // An emailed code can be longer than six: typed by hand, only they know where it ends.
            if step == .second ? c.count == 6 : whole || c.count == 8 { check() }
        }
        .interactiveDismissDisabled(busy != nil)
    }

    private func title(_ s: String, _ under: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x8) {
            PageTitle(s).lineHeight(.title).accessibilityAddTraits(.isHeader)
            Text(under).kitType(.text).lineHeight(.text)
        }
        .foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true)
    }
    private func field(_ icon: String, @ViewBuilder _ field: () -> some View) -> some View {
        SignField(icon: icon) { field().focused($typing) }.onTapGesture { typing = true }
    }

    private func run(_ words: String, _ work: @escaping () async throws -> Void) {
        guard busy == nil else { return }
        busy = words; problem = nil
        Task {
            do { try await work() }
            catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {}
            // The first step was right, whichever it was.
            catch let e as SocialError where e == .second { code = ""; step = .second; try? await Task.sleep(for: .milliseconds(100)); typing = true }
            catch { problem = (error as? SocialError ?? .server).words }
            busy = nil
        }
    }
    private func send() {
        if review { problem = nil; step = .code; return }
        run(tr("Sending the code")) {
            try await social.sendCode(to: address)
            again = .now + 60; code = ""; step = .code
            try? await Task.sleep(for: .milliseconds(100)); typing = true
        }
    }
    /// Who can help when the codes are lost.
    private static let help = "cursive-support@googlegroups.com"
    private func check() {
        if step == .second {
            return run(tr("Checking the code")) {
                do { finish(try await social.enter(second: code)) }
                catch {
                    if await social.api.user != nil { return finish(try await social.known()) }
                    // It stood here for too long: from the start again.
                    code = ""; if await !social.isHalfway() { step = .door }; throw error
                }
            }
        }
        if review { return run(tr("Signing in")) { finish(try await social.enter(review: password)) } }
        run(tr("Checking the code")) {
            do { finish(try await social.enter(email: address, code: code)) }
            // The code was right and only the look-up of the name failed: the code works once, so go on from the account.
            catch { if await social.api.user != nil { finish(try await social.known()) } else { code = ""; throw error } }
        }
    }
    private func apple(_ answer: Result<ASAuthorization, any Error>) {
        if case .failure(let e as ASAuthorizationError) = answer, e.code == .canceled { return }
        run(tr("Signing in")) {
            guard let one = try? answer.get().credential as? ASAuthorizationAppleIDCredential, let note = one.identityToken.map({ String(decoding: $0, as: UTF8.self) })
            else { throw SocialError(words: tr("Apple could not sign you in. Try again, or use your email.")) }
            finish(try await social.enter(apple: note, nonce: nonce, name: one.fullName?.formatted()))
        }
    }
    private func google() {
        typing = false
        run(tr("Opening Google")) {
            let secret = SocialAPI.secret(), nonce = SocialAPI.secret(), state = SocialAPI.secret()
            let url = try await web.authenticate(using: SocialAPI.google(secret: secret, nonce: nonce, state: state), callback: .customScheme(SocialAPI.googleScheme), additionalHeaderFields: [:])
            let said = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
            // An answer to some other visit is not ours.
            guard said?.first(where: { $0.name == "state" })?.value == state else { throw SocialError.server }
            // Google's own page had "Cancel" pressed, or it refused.
            guard let code = said?.first(where: { $0.name == "code" })?.value else {
                if said?.first(where: { $0.name == "error" })?.value == "access_denied" { return }
                throw SocialError.server
            }
            finish(try await social.enter(google: code, secret: secret, nonce: nonce))
        }
    }
    private func finish(_ known: Bool) { if known { dismiss() } else { step = .name } }
}

/// Something to type into: its sign and the words, round as the buttons are.
struct SignField<Field: View>: View {
    var icon: String
    @ViewBuilder var field: Field
    var body: some View {
        HStack(spacing: Spacing.x12) {
            Image(systemName: icon).font(.system(size: 18, weight: .regular)).frame(width: 24).accessibilityHidden(true)
            field.kitType(.text).frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Kit.ink).tint(Kit.ink)
        .padding(.leading, Spacing.x24).padding(.trailing, Spacing.x8).frame(minHeight: Pill.height)
        .background { Pill.shape.fill(Kit.paper); Pill.shape.strokeBorder(Kit.ink.opacity(0.2)) }
        .contentShape(Pill.shape)
    }
}
