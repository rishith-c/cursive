import AuthenticationServices

/// Asks Apple once more, as an account is deleted: the code it gives lets our server tell Apple to forget Cursive. Nil when
/// they close Apple's sheet or it fails; the account is deleted all the same.
@MainActor final class AppleCode: NSObject, ASAuthorizationControllerDelegate {
    private var done: CheckedContinuation<String?, Never>?

    static func fresh() async -> String? {
        let one = AppleCode(), c = ASAuthorizationController(authorizationRequests: [ASAuthorizationAppleIDProvider().createRequest()])
        c.delegate = one
        let code = await withCheckedContinuation { one.done = $0; c.performRequests() }
        withExtendedLifetime((one, c)) {}
        return code
    }
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization a: ASAuthorization) {
        done?.resume(returning: (a.credential as? ASAuthorizationAppleIDCredential)?.authorizationCode.map { String(decoding: $0, as: UTF8.self) }); done = nil
    }
    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error) { done?.resume(returning: nil); done = nil }
}
