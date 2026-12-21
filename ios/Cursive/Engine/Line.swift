import FoundationModels

/// One honest line about a gem. It uses only the name, kind, distance and area, and never adds facts.
enum Line {
    static func template(_ gem: Gem) -> String {
        let a = "aeiou".contains(gem.kind.noun.first!) ? "An" : "A"
        return "\(a) \(gem.kind.noun) \(gem.distance) away" + (gem.height.map { ", \($0) high" } ?? "") + (gem.area.map { ", in \($0)." } ?? ".")
    }

    /// The place page's line, from facts only: how high, how far, which way to face. Nil when there is nothing true to add.
    static func facts(_ gem: Gem, sky: SkyCall?) -> String? {
        guard let height = gem.height, [.peak, .view].contains(gem.kind) else { return nil }
        if sky != nil { return "\(height) up and \(gem.distance) from you. When low cloud settles below the top, face east at sunrise to see it lit." }
        return "\(height) up and \(gem.distance) from you. Face east for sunrise and west for sunset."
    }

    /// Written on this phone by Apple Intelligence when it is on, otherwise the template.
    static func write(_ gem: Gem) async -> String {
        guard case .available = SystemLanguageModel.default.availability else { return template(gem) }
        let session = LanguageModelSession(instructions: """
            Write one short, plain sentence saying what the place is and how far or how high it is. Use only the facts given. \
            Do not mention ratings, reviews, prices, opening hours, history, food, views or anything else not given. \
            No quotation marks. At most 18 words.
            """)
        let facts = "Name: \(gem.name). Kind: \(gem.kind.noun). Distance: \(gem.distance)." + (gem.height.map { " Height: \($0)." } ?? "") + (gem.area.map { " Area: \($0)." } ?? "")
        guard let text = try? await session.respond(to: facts).content.trimmingCharacters(in: .whitespacesAndNewlines) else { return template(gem) }
        return honest(text, gem: gem) ? text : template(gem)
    }

    /// Words a line may use besides the facts: joining words only, so it cannot describe what it does not know.
    static let glue: Set<String> = ["a", "an", "the", "in", "at", "is", "it", "its", "just", "only", "away", "near", "nearby", "close", "out", "to", "of", "and", "with", "for", "this", "that", "from", "you", "your", "here", "there", "right", "around",
        "by", "on", "up", "down", "over", "mi", "mile", "miles", "km", "kilometers", "kilometres", "ft", "feet", "m", "meters", "metres", "high",
        "tall", "drive", "trip", "spot", "place", "little", "about", "within", "less", "than", "under"]

    /// Rejects a line that uses a word not in the facts or the joining words, or a number the facts do not hold, or that
    /// does not say how far or how high ("Come visit Mount Davidson in San Francisco" says nothing).
    static func honest(_ text: String, gem: Gem) -> Bool {
        let given = [gem.name, gem.kind.noun, gem.kind.title, gem.distance, gem.height ?? "", gem.area ?? ""].joined(separator: " ")
        let words = { (s: String) in Set(s.lowercased().split { !$0.isLetter }.map(String.init)) }
        let allowed = words(given).union(glue)
        let digits = text.filter(\.isNumber)
        return !text.isEmpty && text.count <= 160 && !text.contains("\n")
            && digits.allSatisfy { given.contains($0) }
            && (text.contains(gem.distance) || gem.height.map(text.contains) ?? false)
            && words(text).isSubset(of: allowed)
    }
}
