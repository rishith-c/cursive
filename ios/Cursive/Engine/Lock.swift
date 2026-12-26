import LocalAuthentication
import SwiftUI

/// The Face ID lock: off until it is turned on. A minute away from the app closes it; an outing being recorded never
/// does, since its controls must work with gloves on. The cover is its own window, so it is over sheets too, and it is
/// up before iOS takes the picture for the app switcher.
@MainActor @Observable final class Lock {
    static let key = "faceLock"
    private(set) var on: Bool
    private(set) var locked = false
    /// The phone has something to ask with: a face, a finger or a passcode.
    static var possible: Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) }
    static var name: String {
        let c = LAContext(); _ = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return switch c.biometryType { case .touchID: "Touch ID"; case .faceID: "Face ID"; default: "your passcode" }
    }
    @ObservationIgnored private var window: UIWindow?
    @ObservationIgnored private var left: Date?
    @ObservationIgnored private var asking = false

    init() { on = UserDefaults.standard.bool(forKey: Self.key); locked = on }

    /// True when the phone says it is them. A phone with no passcode at all has nothing to ask.
    static func ask(_ why: String) async -> Bool {
        guard possible else { return true }
        return (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: why)) ?? false
    }
    func set(_ new: Bool) async {
        guard new != on, await Self.ask(new ? "Turn on the lock." : "Turn off the lock.") else { return }
        on = new; UserDefaults.standard.set(new, forKey: Self.key)
    }
    func forget() { on = false; locked = false; UserDefaults.standard.removeObject(forKey: Self.key); cover(false) }

    func phase(_ now: ScenePhase, recording: Bool) {
        guard on else { return }
        switch now {
        case .background:
            guard !recording else { return }
            left = left ?? .now; cover(true)
        case .active:
            if recording { locked = false; left = nil; cover(false); return }
            if let left, Date.now.timeIntervalSince(left) > 60 { locked = true }
            left = nil
            if locked { cover(true); Task { await open() } } else { cover(false) }
        // Starting up: covered before the first picture.
        default: if locked { cover(true) }
        }
    }
    func open() async {
        guard !asking else { return }
        asking = true; defer { asking = false }
        if await Self.ask("Open Cursive.") { locked = false; cover(false) }
    }
    private func cover(_ up: Bool) {
        if !up { window?.isHidden = true; window = nil; return }
        guard window == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let w = UIWindow(windowScene: scene)
        w.windowLevel = .alert + 1
        w.rootViewController = UIHostingController(rootView: Cover(lock: self))
        w.isHidden = false; window = w
    }
    private struct Cover: View {
        var lock: Lock
        var body: some View {
            VStack {
                Spacer()
                Text("Cursive").kitTitle(40).foregroundStyle(Kit.ink)
                Spacer()
                KitButton(text: "Unlock") { Task { await lock.open() } }.opacity(lock.locked ? 1 : 0).disabled(!lock.locked)
            }
            .padding(Spacing.margin).frame(maxWidth: .infinity, maxHeight: .infinity).background(Kit.paper).tint(Kit.ink)
        }
    }
}
