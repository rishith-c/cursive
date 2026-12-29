import LocalAuthentication
import SwiftUI

/// The Face ID lock: off until it is turned on. A minute away from the app closes it. An outing being recorded keeps an
/// open app open, since its controls must work with gloves on, but never opens a closed one. The cover is its own window,
/// so it is over sheets too, and it is up before iOS takes the picture for the app switcher.
@MainActor @Observable final class Lock {
    static let key = "faceLock"
    private(set) var on: Bool
    private(set) var locked = false
    /// The phone has something to ask with: a face, a finger or a passcode.
    static var possible: Bool {
        #if DEBUG
        if Dump.args.contains("-noface") { return true }
        #endif
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }
    static var name: String {
        let c = LAContext(); _ = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return switch c.biometryType { case .touchID: tr("Touch ID"); case .faceID: tr("Face ID"); default: tr("your passcode") }
    }
    @ObservationIgnored private var window: UIWindow?
    /// When the app was left, by a clock that nobody can set, and the outing that was being recorded then.
    @ObservationIgnored private var left: (at: ContinuousClock.Instant, outing: UUID?)?
    @ObservationIgnored private var asking = false
    /// Asks whoever holds the phone. A test answers by itself.
    @ObservationIgnored private let asks: @MainActor (String) async -> Bool

    init(asks: @escaping @MainActor (String) async -> Bool = { await Lock.ask($0) }) {
        self.asks = asks
        on = UserDefaults.standard.bool(forKey: Self.key); locked = on
    }

    /// True when the phone says it is them. A phone with no passcode at all has nothing to ask.
    static func ask(_ why: String) async -> Bool {
        guard possible else { return true }
        #if DEBUG
        if Dump.args.contains("-noface") { return false }
        if Dump.args.contains("-yesface") { return true }
        #endif
        return (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: why)) ?? false
    }
    func set(_ new: Bool) async {
        guard new != on, await asks(new ? tr("Turn on the lock.") : tr("Turn off the lock.")) else { return }
        on = new; UserDefaults.standard.set(new, forKey: Self.key)
    }
    func forget() { on = false; locked = false; UserDefaults.standard.removeObject(forKey: Self.key); cover(false) }

    func phase(_ now: ScenePhase, recording outing: UUID?, at time: ContinuousClock.Instant = .now) {
        guard on else { return }
        // An outing can end on the Lock Screen or the watch, and anybody can have Siri start one: only the one the owner left
        // running spares the question. Asked before the app is seen again.
        if now != .background, let left, outing == nil || outing != left.outing, time - left.at > .seconds(60) { locked = true }
        switch now {
        case .background:
            left = left ?? (time, outing)
            if locked || outing == nil { cover(true) }
        case .active:
            left = nil
            if locked { cover(true); Task { await open() } } else { cover(false) }
        // Starting up, or on the way back: covered before the first picture.
        default: if locked { cover(true) }
        }
    }
    func open() async {
        guard !asking else { return }
        asking = true; defer { asking = false }
        if await asks(tr("Open Cursive.")) { locked = false; cover(false) }
    }
    private func cover(_ up: Bool) {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        // VoiceOver would read what is behind it, and a keyboard left open would go on typing there.
        for w in scene.windows where w !== window { w.accessibilityElementsHidden = up; if up, locked { w.endEditing(true) } }
        if !up { window?.isHidden = true; window = nil; return }
        guard window == nil else { return }
        let w = UIWindow(windowScene: scene)
        w.windowLevel = .alert + 1; w.accessibilityViewIsModal = true
        w.rootViewController = UIHostingController(rootView: Cover(lock: self))
        w.isHidden = false; window = w
    }
    private struct Cover: View {
        var lock: Lock
        var body: some View {
            VStack {
                Spacer()
                Text(verbatim: "Cursive").kitTitle(40).foregroundStyle(Kit.ink)
                Spacer()
                KitButton(text: tr("Unlock")) { Task { await lock.open() } }.opacity(lock.locked ? 1 : 0).disabled(!lock.locked)
            }
            .padding(Spacing.margin).frame(maxWidth: .infinity, maxHeight: .infinity).background(Kit.paper).tint(Kit.ink)
        }
    }
}
