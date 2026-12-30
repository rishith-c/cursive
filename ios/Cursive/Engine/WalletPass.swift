import CryptoKit
import PassKit

/// Your code as a card in Apple Wallet. Whoever signs such a card needs a key that must never be in an app, so our server
/// makes it (backend/supabase/functions/wallet-pass). Until that is set up there, or while it cannot be reached, the app
/// does not speak of Wallet at all.
@MainActor @Observable final class WalletPass {
    static let shared = WalletPass()
    /// The card, ready to be added. nil: no button.
    private(set) var pass: PKPass?
    /// Whose name is on it: after a new username it is another card.
    @ObservationIgnored private var asked: String?
    @ObservationIgnored private let can: Bool
    @ObservationIgnored private let fetch: @Sendable (SocialAPI) async throws -> Data
    @ObservationIgnored private let kept: UserDefaults
    /// A mark of the card that was added last, not the name on it: the same one is not offered again while it is there.
    private static let key = "walletCard"
    private var mark: String { SHA256.hash(data: Data((asked ?? "").utf8)).prefix(8).map { String($0, radix: 16) }.joined(separator: " ") }
    init(can: Bool = PKAddPassesViewController.canAddPasses(), kept: UserDefaults = .standard, fetch: @escaping @Sendable (SocialAPI) async throws -> Data = { try await $0.walletPass() }) { self.can = can; self.kept = kept; self.fetch = fetch }

    /// Asked once for a name while the app runs, when the page with the code is opened.
    func look(for me: Profile?, _ api: SocialAPI) async {
        let who = me.map { "\($0.id) \($0.handle) \($0.name)" }
        guard who != asked else { return }
        asked = who; pass = nil
        guard who != nil, can, let made = try? await fetch(api), who == asked else { return }
        guard let card = Self.read(made), !(kept.string(forKey: Self.key) == mark && PKPassLibrary.isPassLibraryAvailable() && PKPassLibrary().containsPass(card)) else { return }
        pass = card
    }
    /// Added: the button goes.
    func done(_ added: Bool) { if added { kept.set(mark, forKey: Self.key); pass = nil } }

    /// Only a whole card, signed so that this iPhone takes it.
    nonisolated static func read(_ data: Data) -> PKPass? {
        // It begins as every zip does; an answer in words is no card.
        guard data.starts(with: [0x50, 0x4B]), let pass = try? PKPass(data: data), pass.passType == .barcode else { return nil }
        return pass
    }
}
