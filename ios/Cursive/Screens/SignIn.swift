import AuthenticationServices
import SwiftUI

/// Opened by the first thing that needs an account: Apple, Google, or a code to an email address; then a name, if it is new.
/// Signed in already, it is the page that changes the name.
struct Introduction: View {
    /// Said when it is over: whether there is an account now.
    var done: (Bool) -> Void = { _ in }
    @Environment(Social.self) private var social
    @Environment(\.dismiss) private var dismiss
    @Environment(\.webAuthenticationSession) private var web
    /// The whole app waits here: nothing to close.
    @Environment(\.door) private var gate
    @State private var reading: WordsPage.Page?
    private enum Step { case door, code, name }
    @State private var step = Step.door
    @State private var email = ""
    @State private var code = ""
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
            if social.signedIn || step == .name { NamePage { step = .door; email = ""; code = "" } }
            else { door }
        }
        .onDisappear { done(social.signedIn) }
        .task {
            // Signed in before, and closed at the name: that is where it goes on.
            if !social.signedIn, await social.api.user != nil { if (try? await social.known()) == true { dismiss() } else { step = .name } }
        }
    }

    private var address: String { email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    private var looksRight: Bool { address.wholeMatch(of: /[^@\s]+@[^@\s]+\.[^@\s.]{2,}/) != nil }

    private var door: some View {
        Standing {
            VStack(alignment: .leading, spacing: 0) {
                if step == .door {
                    Text(!gate ? "Go with friends" : "Sign in to Cursive").kitTitle(!gate ? 30 : 40).foregroundStyle(Kit.ink).accessibilityAddTraits(.isHeader)
                    Text(!gate ? "Sign in to share plans and chat. Your friends stay with you on any phone." : "Your profile, friends and plans, on any phone.").kitType(.text).foregroundStyle(!gate ? Kit.muted : Kit.ink).padding(.top, Spacing.x8)
                    SignInWithAppleButton(.continue) { r in nonce = SocialAPI.secret(); r.requestedScopes = [.fullName, .email]; r.nonce = SocialAPI.hashed(nonce); typing = false } onCompletion: { apple($0) }
                        .signInWithAppleButtonStyle(.black).frame(height: Pill.height).clipShape(Pill.shape).disabled(busy != nil).padding(.top, Spacing.x24)
                    Button(action: google) {
                        HStack(spacing: Spacing.x12) { Image("google").resizable().frame(width: 20, height: 20); Text("Continue with Google") }
                            .font(Kit.inter(17, 550)).foregroundStyle(Kit.ink).padding(.vertical, Spacing.x8)
                            .frame(maxWidth: .infinity, minHeight: Pill.height)
                            .background { Pill.shape.fill(Kit.paper); Pill.shape.strokeBorder(Kit.line) }
                            .contentShape([.interaction, .accessibility], Pill.shape)
                    }
                    .buttonStyle(Pressed()).disabled(busy != nil).padding(.top, Spacing.x12)
                    line("Or use your email") {
                        TextField("", text: $email, prompt: Text("name@example.com").foregroundStyle(Kit.muted)).keyboardType(.emailAddress).textContentType(.emailAddress).textInputAutocapitalization(.never)
                            .autocorrectionDisabled().submitLabel(.continue).onSubmit { if looksRight { send() } }.accessibilityLabel("Email")
                    }
                    .padding(.top, Spacing.x16)
                } else if review {
                    Text("App Review").kitTitle(30).foregroundStyle(Kit.ink).accessibilityAddTraits(.isHeader)
                    Text("The password is in the review notes.").kitType(.text).foregroundStyle(Kit.muted).padding(.top, Spacing.x8)
                    line("Password") { SecureField("", text: $password).textContentType(.password).submitLabel(.continue).onSubmit(check).accessibilityLabel("Password") }.padding(.top, Spacing.x24)
                } else {
                    Text("Check your email").kitTitle(30).foregroundStyle(Kit.ink).accessibilityAddTraits(.isHeader)
                    Text("We sent a code to \(address).").kitType(.text).foregroundStyle(Kit.muted).padding(.top, Spacing.x8)
                    line("Six-digit code") {
                        TextField("", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode).font(Kit.inter(28, 500)).monospacedDigit().kerning(6).accessibilityLabel("Code")
                    }
                    .padding(.top, Spacing.x24)
                }
                if let problem { Text(problem).kitType(.secondary).foregroundStyle(Kit.ink).padding(.top, Spacing.x12).accessibilityIdentifier("socialProblem") }
                if step == .door {
                    Text("By continuing you agree to the [Terms](cursive://terms) and [Privacy](cursive://privacy). No password, ever.")
                        .kitType(.secondary).foregroundStyle(Kit.muted).tint(Kit.ink).padding(.top, Spacing.x16)
                        .environment(\.openURL, OpenURLAction { url in reading = WordsPage.Page(rawValue: url.host() ?? ""); return .handled })
                } else if !review {
                    TimelineView(.periodic(from: .now, by: 1)) { t in
                        let left = Int(again.timeIntervalSince(t.date).rounded(.up))
                        if left > 0 { Text("You can ask for another in \(left) s.").kitType(.secondary).foregroundStyle(Kit.muted).monospacedDigit().frame(minHeight: 44) }
                        else { KitButton(text: "Send another code", style: .quiet, enabled: busy == nil, action: send) }
                    }
                    .padding(.top, Spacing.x8)
                }
            }
        }
        .sheet(item: $reading) { WordsPage(page: $0).presentationBackground(Kit.paper).presentationCornerRadius(Kit.radius + 10) }
        .actionBar {
            if step != .door || !gate {
                KitButton(text: step == .door ? "Not now" : "Change email", style: .quiet, enabled: busy == nil) {
                    if step == .door { dismiss() } else { step = .door; code = ""; password = ""; problem = nil }
                }
            }
        } main: {
            if let busy { KitWaiting(text: busy) }
            else if step == .door { KitButton(text: review ? "Continue" : "Email me a code", enabled: looksRight, action: send) }
            else { KitButton(text: "Continue", enabled: review ? !password.isEmpty : code.count == 6, action: check) }
        }
        .onChange(of: code) { _, c in
            let digits = String(c.filter(\.isWholeNumber).prefix(6))
            if digits != c { code = digits } else if c.count == 6 { check() }
        }
        .interactiveDismissDisabled(busy != nil)
    }

    private func line(_ title: String, @ViewBuilder _ field: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x4) {
            Text(title).kitType(.secondary).foregroundStyle(Kit.muted).accessibilityHidden(true)
            field().kitType(.text, 550).foregroundStyle(Kit.ink).tint(Kit.ink).focused($typing).frame(minHeight: 44)
        }
        .padding(.top, Spacing.x12).overlay(alignment: .bottom) { Hairline() }
        .contentShape(.rect).onTapGesture { typing = true }
    }

    private func run(_ words: String, _ work: @escaping () async throws -> Void) {
        guard busy == nil else { return }
        busy = words; problem = nil
        Task {
            do { try await work() }
            catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {}
            catch { problem = (error as? SocialError ?? .server).words }
            busy = nil
        }
    }
    private func send() {
        if review { problem = nil; step = .code; return }
        run("Sending the code") {
            try await social.sendCode(to: address)
            again = .now + 60; code = ""; step = .code
            try? await Task.sleep(for: .milliseconds(100)); typing = true
        }
    }
    private func check() {
        if review { return run("Signing in") { finish(try await social.enter(review: password)) } }
        run("Checking the code") {
            do { finish(try await social.enter(email: address, code: code)) }
            // The code was right and only the look-up of the name failed: the code works once, so go on from the account.
            catch { if await social.api.user != nil { finish(try await social.known()) } else { code = ""; throw error } }
        }
    }
    private func apple(_ answer: Result<ASAuthorization, any Error>) {
        if case .failure(let e as ASAuthorizationError) = answer, e.code == .canceled { return }
        run("Signing in") {
            guard let one = try? answer.get().credential as? ASAuthorizationAppleIDCredential, let note = one.identityToken.map({ String(decoding: $0, as: UTF8.self) })
            else { throw SocialError(words: "Apple could not sign you in. Try again, or use your email.") }
            finish(try await social.enter(apple: note, nonce: nonce, name: one.fullName?.formatted()))
        }
    }
    private func google() {
        typing = false
        run("Opening Google") {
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
