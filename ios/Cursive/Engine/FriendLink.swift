import Foundation

/// The link to one person, by their username: what their QR code holds and what they send. It opens their page and nothing
/// more; nobody becomes a friend by a link.
enum FriendLink {
    /// Our website, since the iPhone's Camera and Messages open only a web address, with or without the app. The page there
    /// hands over to `cursive://add/NAME`.
    static let host = "gocursive.vercel.app"

    static func url(_ handle: String) -> URL? {
        guard let name = name(handle) else { return nil }
        // In a message, a full stop at the end is taken for the end of the sentence.
        return URL(string: "https://\(host)/add/\(name)\(name.hasSuffix(".") ? "/" : "")")
    }

    /// The username in a link of ours, and nil for everything else: a code on a wall can hold any address there is.
    static func handle(in url: URL) -> String? {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false), c.user == nil, c.password == nil, c.port == nil else { return nil }
        var parts = c.percentEncodedPath.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        // The path begins with a stroke, and may end with one.
        guard parts.first == "" else { return nil }
        parts.removeFirst(); if parts.last == "" { parts.removeLast() }
        switch (c.scheme?.lowercased(), c.host?.lowercased()) {
        case ("https", host): return parts.count == 2 && parts[0] == "add" ? name(parts[1]) : nil
        case ("cursive", "add"): return parts.count == 1 ? name(parts[0]) : nil
        default: return nil
        }
    }
    /// The same, for what a camera reads out of a code.
    static func handle(in text: String) -> String? { URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { handle(in: $0) } }

    /// A username as the server allows one: 3 to 20 small letters, numbers, dots or underscores.
    private static func name(_ s: String) -> String? {
        let small = s.lowercased()
        return small.wholeMatch(of: /[a-z0-9_.]{3,20}/) == nil ? nil : small
    }
}
