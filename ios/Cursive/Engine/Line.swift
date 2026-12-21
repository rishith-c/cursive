import FoundationModels

/// One honest line about a gem. It uses only the name, kind, distance and area, and never adds facts.
enum Line {
    static func template(_ gem: Gem) -> String {
        let a = "aeiou".contains(gem.kind.noun.first!) ? "An" : "A"
        return "\(a) \(gem.kind.noun) \(gem.distance) away" + (gem.height.map { ", \($0) high" } ?? "") + (gem.area.map { ", in \($0)." } ?? ".")
    }

    /// Written on this phone by Apple Intelligence when it is on, otherwise the template.
    static func write(_ gem: Gem) async -> String {
        guard case .available = SystemLanguageModel.default.availability else { return template(gem) }
        let session = LanguageModelSession(instructions: """
            Write one short, warm sentence inviting someone to visit a place. Use only the facts given. \
            Do not mention ratings, reviews, prices, opening hours, history, food, views or anything else not given. \
            No quotation marks. At most 18 words.
            """)
        let facts = "Name: \(gem.name). Kind: \(gem.kind.noun). Distance: \(gem.distance)." + (gem.height.map { " Height: \($0)." } ?? "") + (gem.area.map { " Area: \($0)." } ?? "")
        guard let text = try? await session.respond(to: facts).content.trimmingCharacters(in: .whitespacesAndNewlines) else { return template(gem) }
        return honest(text, gem: gem) ? text : template(gem)
    }

    /// Rejects a line that adds numbers or claims the facts do not hold.
    static func honest(_ text: String, gem: Gem) -> Bool {
        let given = gem.name + gem.distance + (gem.height ?? "") + (gem.area ?? "")
        let digits = text.filter(\.isNumber)
        let claims = ["star", "rating", "rated", "review", "open", "hour", "price", "$", "famous", "award", "best", "oldest", "since", "\n"]
        return !text.isEmpty && text.count <= 160
            && digits.allSatisfy { given.contains($0) }
            && !claims.contains { text.lowercased().contains($0) && !given.lowercased().contains($0) }
    }
}
