import Foundation
import LocalAuthentication

/// Whoever holds the phone, asked by the phone before what must not happen at one tap: a change to the second step of the
/// sign-in, and deleting the account. Cursive has no lock of its own; the iPhone locks any app (Screens/FaceIDPage.swift).
@MainActor enum Owner {
    /// What this iPhone asks with. `-asksby face`, `finger`, `code` or `none` stands in for it, to look at the words.
    enum Way: String { case face, finger, code }
    static var way: Way {
        #if DEBUG
        if let said { return Way(rawValue: said) ?? .face }
        #endif
        let c = LAContext(); var no: NSError?
        let can = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &no)
        return way(c.biometryType, can ? nil : no.flatMap { LAError.Code(rawValue: $0.code) })
    }
    /// A phone that knows no face or finger yet asks for its passcode. Without a passcode it still calls its lock by what it
    /// is built for, and asks for a passcode first.
    static func way(_ type: LABiometryType, _ no: LAError.Code?) -> Way {
        if no == .biometryNotEnrolled { return .code }
        return switch type { case .faceID: .face; case .touchID: .finger; default: .code }
    }

    /// The phone has something to ask with: a face, a finger or a passcode.
    static var possible: Bool {
        #if DEBUG
        if let said { return said != "none" }
        if Dump.args.contains("-noface") { return true }
        #endif
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }
    /// True when the phone says it is them. A phone with no passcode at all has nothing to ask. `-noface` and `-yesface`
    /// answer for it.
    static func ask(_ why: String) async -> Bool {
        guard possible else { return true }
        #if DEBUG
        if Dump.args.contains("-noface") { return false }
        if Dump.args.contains("-yesface") { return true }
        #endif
        return (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: why)) ?? false
    }
    #if DEBUG
    private static var said: String? { UserDefaults.standard.string(forKey: "asksby") }
    #endif
}

/// The lock Cursive had of its own until the end of 2026. It locks nothing any more; whoever had it on is told once.
enum FormerLock {
    private static let key = "faceLock"
    static func wasOn(_ d: UserDefaults = .standard) -> Bool { d.bool(forKey: key) }
    static func told(_ d: UserDefaults = .standard) { d.removeObject(forKey: key) }
}
