import Foundation

/// Friends' plans, for the one line of news on Discover when nobody has asked you along. Empty in the released app;
/// the debug launch argument `-friends` shows a sample.
enum Friends {
    struct Plan: Equatable {
        var names: [String]
        var place: String
        var day: Date
        /// Where the plan goes, so Join can open it.
        var kind: Kind = .view
        var latitude = 0.0, longitude = 0.0

        /// "Maya and Eli are going to East Peak on Saturday."
        func sentence(now: Date = .now, calendar: Calendar = .current) -> String {
            let first = names.map { $0.split(separator: " ").first.map(String.init) ?? $0 }
            let who: String
            switch first.count {
            case 0: who = "Friends are"
            case 1: who = "\(first[0]) is"
            case 2: who = "\(first[0]) and \(first[1]) are"
            default: who = "\(first[0]), \(first[1]) and \(first.count - 2) more are"
            }
            let when = calendar.isDate(day, inSameDayAs: now) ? "today"
                : calendar.isDate(day, inSameDayAs: calendar.date(byAdding: .day, value: 1, to: now)!) ? "tomorrow"
                : "on " + day.formatted(.dateTime.weekday(.wide))
            return "\(who) going to \(place) \(when)"
        }
        var sentence: String { sentence() }
    }

    @MainActor static var news: [Plan] {
        #if DEBUG
        if Dump.args.contains("-friends") {
            let saturday = Calendar.current.nextDate(after: .now, matching: DateComponents(weekday: 7), matchingPolicy: .nextTime)!
            return [Plan(names: ["Maya Lin", "Eli Park"], place: "East Peak", day: saturday, kind: .peak, latitude: 37.9293, longitude: -122.5776)]
        }
        #endif
        return []
    }
}
