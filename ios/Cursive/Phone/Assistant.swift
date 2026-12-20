import Foundation
import FoundationModels

/// Apple's model on this phone. It understands what you said and chooses words; the app supplies and checks every fact.
@MainActor enum Assistant {
    /// Says which engine is in use.
    static var engine: String {
        switch SystemLanguageModel.default.availability {
        case .available: "Apple Intelligence on this phone"
        case .unavailable(.appleIntelligenceNotEnabled): "Simple words only. Apple Intelligence is off"
        case .unavailable(.modelNotReady): "Simple words only. Apple Intelligence is getting ready"
        case .unavailable: "Simple words only on this iPhone"
        }
    }

    @Generable struct Heard {
        @Guide(description: "The sport, only if it is said or clear", .anyOf(["run", "night", "swim", "ride", "hike", "trail", "snow", "climb", "paddle", "surf", "race", "wander"]))
        var mode: String?
        @Guide(description: "How it should feel, only if said", .anyOf(["easy", "steady", "hard"])) var feel: String?
        @Guide(description: "A named place, in the person's exact words") var place: String?
        @Guide(description: "A kind of place, such as peak, water, park or view") var scenery: String?
        @Guide(description: "When, in the person's exact words") var when: String?
        @Guide(description: "Who comes along, in the person's exact words") var with: String?
        @Guide(description: "The distance as a number, only if said") var distance: Double?
        @Guide(description: "The unit of the distance", .anyOf(["miles", "kilometres"])) var unit: String?
        @Guide(description: "The time in minutes, only if said") var minutes: Double?
    }

    static func understand(_ text: String, today: String) async -> Request {
        guard SystemLanguageModel.default.isAvailable else { return Request(parsing: text) }
        let session = LanguageModelSession(model: SystemLanguageModel.default, tools: [Facts(text: today)],
                                           instructions: "You fill in what a person asked for before a run or another outdoor activity. Leave out anything they did not say. Never guess a number.")
        guard let heard = try? await session.respond(to: text, generating: Heard.self).content else { return Request(parsing: text) }
        var r = Request(mode: heard.mode, minutes: heard.minutes, feel: heard.feel.flatMap(Request.Feel.init), place: heard.place,
                        scenery: heard.scenery, when: heard.when, with: heard.with)
        r.metres = heard.distance.map { $0 * (heard.unit == "kilometres" ? 1000 : 1609.344) }
        return r.checked(against: text)
    }

    /// One sentence about the facts. The app's own sentence is used if the model is off, or says a number it was not given.
    static func sentence(_ task: String, facts: String, otherwise: String) async -> String {
        guard SystemLanguageModel.default.isAvailable else { return otherwise }
        let session = LanguageModelSession(model: SystemLanguageModel.default, tools: [Facts(text: facts)],
                                           instructions: "You are a calm running companion. Call the facts tool, then answer in one short, plain sentence. Only use facts and numbers from the tool, written exactly as they are. If the facts do not answer it, say that you do not know. No medical advice.")
        guard let s = try? await session.respond(to: task).content.trimmingCharacters(in: .whitespacesAndNewlines),
              !s.isEmpty, s.count < 160, onlyKnownNumbers(s, facts: facts) else { return otherwise }
        return s
    }

    struct Facts: Tool {
        let name = "facts"
        let description = "Today's real numbers from this phone."
        let text: String
        @Generable struct Arguments { @Guide(description: "What you want to know") var topic: String }
        func call(arguments: Arguments) async throws -> String { text }
    }
}
