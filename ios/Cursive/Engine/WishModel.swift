import FoundationModels

/// The shape the on-device model fills in (guided generation). It only reads the sentence; it adds no facts.
@Generable struct ParsedWish {
    @Guide(description: "The kind of place wanted. peak = mountain or summit; water = swimming, lake or river; anything if not clear.")
    var want: Want
    @Guide(description: "aboveClouds only if they want to be above the clouds; none if no mood is said.")
    var mood: Mood
    var effort: Effort
    @Guide(description: "Longest drive in minutes. 0 if not said.", .range(0...300))
    var driveMinutes: Int
    var when: When
    @Guide(description: "How many people go, the asker included. 1 if not said.", .range(1...30))
    var people: Int
    @Guide(description: "Distance of a run or ride in miles. 0 if not said.", .range(0...200))
    var miles: Double

    @Generable enum Want { case peak, view, water, waterfall, hotSpring, beach, forest, trail, park, cafe, run, ride, anything }
    @Generable enum Mood { case aboveClouds, sunset, sunrise, quiet, snow, none }
    @Generable enum Effort { case easy, medium, hard, any }
    @Generable enum When { case today, tomorrow, weekend, week }
}

extension Wish {
    /// The sentence as a typed wish: by the on-device Apple model when it is on, else the template.
    static func read(_ sentence: String) async -> (Wish, byModel: Bool) {
        let fallback = template(sentence)
        guard case .available = SystemLanguageModel.default.availability else { return (fallback, false) }
        let session = LanguageModelSession(instructions: "Turn what the person wants to go and see into the fields. Use only what the sentence says.")
        guard let p = try? await session.respond(to: sentence, generating: ParsedWish.self).content else { return (fallback, false) }
        var w = Wish()
        w.want = Want(rawValue: "\(p.want)") ?? fallback.want
        w.mood = Mood(rawValue: "\(p.mood)") ?? fallback.mood
        w.effort = Effort(rawValue: "\(p.effort)") ?? .any
        w.when = When(rawValue: "\(p.when)") ?? .week
        w.driveMinutes = p.driveMinutes > 0 ? p.driveMinutes : nil
        w.people = max(1, p.people)
        w.miles = p.miles > 0 ? p.miles : nil
        // The words "above the clouds" always mean a peak, whatever the model thought.
        if fallback.mood == .aboveClouds { w.mood = .aboveClouds; w.want = .peak }
        return (w, true)
    }
}
