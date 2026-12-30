import SwiftUI
import UniformTypeIdentifiers

/// Turning on the second step of signing in: Cursive goes into the app that makes their codes, and the first code proves
/// that it works. Nothing is on before that.
struct SecondStepPage: View {
    /// Said once it is on.
    var done: () -> Void = {}
    @Environment(Social.self) private var social
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var second: SocialAPI.Second?
    /// Cursive should be in their app now: what is left is its code.
    @State private var added = false
    @State private var code = ""
    @State private var copied = false
    @State private var attempt = Try()
    @FocusState private var typing: Bool

    var body: some View {
        PaperPage(title: added ? tr("Type the code") : tr("Two-step sign-in")) {
            words(added ? tr("Your app now shows six digits for Cursive.") : tr("On a new phone, Cursive also asks for a code from your Passwords app. Your other phones are signed out."))
            if added {
                SignField(icon: "number") { CodeField(code: $code).focused($typing) }.onTapGesture { typing = true }.padding(.top, Spacing.x24)
                if let p = attempt.problem { problem(p) }
                if let second { key(second.key).padding(.top, Spacing.x32) }
            } else {
                // Their Passwords app asks for a password to put the code with, and Cursive has none.
                Text(tr("In Passwords, tap + and name it Cursive.")).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x12)
                if let p = attempt.problem { problem(p) }
            }
        }
        .actionBar {
            if !added { KitButton(text: tr("Use another app"), style: .quiet, enabled: !attempt.busy) { begin(byHand: true) } }
        } main: {
            if attempt.busy { KitWaiting(text: added ? tr("Checking the code") : tr("One moment…")) }
            else if added { KitButton(text: tr("Turn on"), enabled: code.count == 6, action: finish) }
            else { KitButton(text: tr("Add to Passwords")) { begin(byHand: false) } }
        }
        .onChange(of: code) { _, c in
            let digits = Social.digits(c)
            if digits != c { code = digits } else if c.count == 6 { finish() }
        }
    }

    private func words(_ s: String) -> some View { Text(s).kitType(.text).lineHeight(.text).fixedSize(horizontal: false, vertical: true) }
    private func problem(_ s: String) -> some View { Text(s).kitType(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x12).accessibilityIdentifier("socialProblem") }
    /// The key the codes are made from, for another app, and to keep: with it the codes come back on a new phone.
    private func key(_ k: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x8) {
            PartHead(tr("Your key"))
            HStack(spacing: Spacing.x12) {
                // Not to be selected: a copy made that way would go to their other devices and stay. The button's does neither.
                Text(Self.spaced(k)).kitType(.text, 550).environment(\.layoutDirection, .leftToRight).speechSpellsOutCharacters().frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("secondKey")
                RoundSign(copied ? "checkmark" : "square.on.square", copied ? tr("Copied") : tr("Copy the key")) { copy(k) }
            }
            Text(tr("Keep it safe. It brings your codes back if you lose them.")).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true)
        }
    }
    /// In fours, as it is easier to type.
    nonisolated static func spaced(_ k: String) -> String {
        stride(from: 0, to: k.count, by: 4).map { String(k.dropFirst($0).prefix(4)) }.joined(separator: " ")
    }
    /// It stays on this phone, and for two minutes.
    private func copy(_ k: String) {
        UIPasteboard.general.setItems([[UTType.plainText.identifier: k]], options: [.localOnly: true, .expirationDate: Date.now + 120])
        copied = true
    }

    private func begin(byHand: Bool) {
        attempt {
            let s = try await social.beginSecond(); second = s
            if !byHand, let link = s.link { openURL(link) { _ in added = true } } else { added = true }
        }
    }
    private func finish() {
        guard let second else { return }
        attempt {
            do { try await social.finishSecond(second, code: code) } catch {
                code = ""
                // Its key opens nothing any more: from the start of this page, with a new one.
                if await social.api.lost { self.second = nil; added = false }
                throw error
            }
            done(); dismiss()
        }
    }
}

/// Six digits, from an email or from an app that makes codes.
struct CodeField: View {
    @Binding var code: String
    var body: some View {
        TextField("", text: $code, prompt: Text(tr("Code")).foregroundStyle(Kit.muted)).keyboardType(.numberPad).textContentType(.oneTimeCode).font(Kit.style(.heading)).monospacedDigit().kerning(code.isEmpty ? 0 : 6).accessibilityLabel(tr("Code"))
    }
}
