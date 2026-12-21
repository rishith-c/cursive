/// What a card and a row say about a gem: facts only, never a sentence repeating its name.
enum Line {
    /// "Peak · 13 mi · 2,572 ft high".
    static func facts(_ gem: Gem) -> String {
        let noun = gem.kind.noun
        return [noun.prefix(1).uppercased() + noun.dropFirst(), gem.distance, gem.height.map { "\($0) high" }].compactMap { $0 }.joined(separator: " · ")
    }

    /// The place page's line, from facts only: how high, how far, which way to face. Nil when there is nothing true to add.
    static func why(_ gem: Gem, sky: SkyCall?) -> String? {
        guard let height = gem.height, [.peak, .view].contains(gem.kind) else { return nil }
        if sky != nil { return "\(height) up and \(gem.distance) from you. When low cloud settles below the top, face east at sunrise to see it lit." }
        return "\(height) up and \(gem.distance) from you. Face east for sunrise and west for sunset."
    }
}
