import Foundation
import Security

extension Glances {
    /// Where the note lies: one item in the Keychain, on this phone only, in a group that the app and its widgets share. None of
    /// our profiles has an App Group. In a build without the shared group nothing is written, and the widgets ask to open Cursive.
    struct Box: Sendable {
        /// Never the account's (`Vault`): nothing of one can be taken for the other.
        var service = "app.cursive.glance", account = "snapshot"
        /// Tests write into the app's own group.
        var shared = true
        static let one = Box()

        private var query: [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account] }
        /// No group is named: whoever reads finds it in every group it may look into.
        func read() -> Snapshot? {
            var out: CFTypeRef?
            guard SecItemCopyMatching(query.merging([kSecReturnData: true]) { a, _ in a } as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
            return Self.decode(data)
        }
        /// False when it could not be written.
        @discardableResult func write(_ note: Snapshot) -> Bool {
            guard let data = Self.encode(note) else { return false }
            var q = query
            if shared { guard let group = Self.group else { return false }; q[kSecAttrAccessGroup] = group }
            // Readable once the phone was unlocked after it started, as the Lock Screen draws while it is locked.
            let new: [CFString: Any] = [kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
            let status = SecItemUpdate(q as CFDictionary, new as CFDictionary)
            if status == errSecSuccess { return true }
            if status != errSecItemNotFound { SecItemDelete(q as CFDictionary) }
            return SecItemAdd(q.merging(new) { a, _ in a } as CFDictionary, nil) == errSecSuccess
        }
        func clear() { SecItemDelete(query as CFDictionary) }

        static func encode(_ note: Snapshot) -> Data? {
            let e = JSONEncoder(); e.dateEncodingStrategy = .secondsSince1970; e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            return try? e.encode(note)
        }
        static func decode(_ data: Data) -> Snapshot? {
            let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970
            // First its form alone: the rest of another one may not even be readable.
            struct Form: Decodable { var form: Int }
            guard (try? d.decode(Form.self, from: data))?.form == Snapshot.form else { return nil }
            return try? d.decode(Snapshot.self, from: data)
        }

        /// The shared group by its full name. The team's letters before it differ from build to build, and a simulator has none:
        /// the phone says them, where it puts an item for which no group is named. That has to be the app's own group. Were it the
        /// shared one, the keys to the account would land there too, and so nothing is written.
        static let group: String? = {
            let ask: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "app.cursive.glance.where", kSecAttrAccount: "where"]
            defer { SecItemDelete(ask as CFDictionary) }
            var out: CFTypeRef?
            SecItemDelete(ask as CFDictionary)
            guard SecItemAdd(ask.merging([kSecReturnAttributes: true, kSecValueData: Data([1])]) { a, _ in a } as CFDictionary, &out) == errSecSuccess,
                  let own = (out as? [CFString: Any])?[kSecAttrAccessGroup] as? String, let id = Bundle.main.bundleIdentifier else { return nil }
            return group(own: own, app: id)
        }()
        static func group(own: String, app: String) -> String? { own.hasSuffix(app) ? own.dropLast(app.count) + "app.cursive.shared" : nil }
    }
}
