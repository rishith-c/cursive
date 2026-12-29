import AuthenticationServices

/// Asks Apple once more, as an account is deleted: the code it gives lets our server tell Apple to forget Cursive. Nil when
/// it fails: the account is deleted all the same. Closing Apple's sheet throws, and then nothing is deleted.
@MainActor final class AppleCode: NSObject, ASAuthorizationControllerDelegate {
    private var done: CheckedContinuation<String?, any Error>?

    static func fresh() async throws -> String? {
        let one = AppleCode(), c = ASAuthorizationController(authorizationRequests: [ASAuthorizationAppleIDProvider().createRequest()])
        c.delegate = one
        defer { withExtendedLifetime((one, c)) {} }
        return try await withCheckedThrowingContinuation { one.done = $0; c.performRequests() }
    }
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization a: ASAuthorization) {
        done?.resume(returning: (a.credential as? ASAuthorizationAppleIDCredential)?.authorizationCode.map { String(decoding: $0, as: UTF8.self) }); done = nil
    }
    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error) {
        if (error as? ASAuthorizationError)?.code == .canceled { done?.resume(throwing: CancellationError()) } else { done?.resume(returning: nil) }
        done = nil
    }
}
