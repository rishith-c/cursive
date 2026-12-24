import FoundationModels

/// The part of a wish the on-device model is trusted with: what kind of place, and the mood.
/// Numbers, effort, day and group size come only from words actually said (the template), because a model fills every field it is given.
@Generable struct ParsedWish {
    @Guide(description: "The kind of place wanted. peak = mountain or summit; water = swimming, lake or river; anything if not clear.")
    var want: Want
    @Guide(description: "aboveClouds only if they want to be above the clouds; none if no mood is said.")
    var mood: Mood

    @Generable enum Want { case peak, view, water, waterfall, hotSpring, beach, forest, trail, park, cafe, run, ride, anything }
    @Generable enum Mood { case aboveClouds, sunset, sunrise, quiet, snow, none }
}

extension Wish {
    /// The sentence as a typed wish: kind and mood by the on-device Apple model when it is on, the rest from the words.
    static func read(_ sentence: String) async -> (Wish, byModel: Bool) {
        var w = template(sentence)
        // The model takes seconds. It is asked only when the words name no kind of place, and never waited for longer.
        guard w.want == .anything, case .available = SystemLanguageModel.default.availability else { return (w, false) }
        let read: ParsedWish? = await Store.answer(within: 2) {
            let session = LanguageModelSession(instructions: "Say what kind of place the person wants to go and see, and the mood. Use only what the sentence says.")
            return try? await session.respond(to: sentence, generating: ParsedWish.self).content
        }
        guard let p = read else { return (w, false) }
        if let want = Want(rawValue: "\(p.want)"), w.want == .anything || want != .anything { w.want = want }
        if let mood = Mood(rawValue: "\(p.mood)"), w.mood == .none { w.mood = mood }
        return (w, true)
    }
}
