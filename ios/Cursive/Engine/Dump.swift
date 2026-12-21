#if DEBUG
import CoreLocation
import MapKit
import Foundation

/// Debug only: `-dump "sentence"` runs the whole ask on the simulator's location and prints what was found, then quits.
@MainActor enum Dump {
    static func runIfAsked() async {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-dump"), i + 1 < args.count else { return }
        let sentence = args[i + 1], pro = args.contains("-pro")
        let start = Date.now
        guard let here = await Here.now() else { print("DUMP no location"); exit(1) }
        let (wish, byModel) = await Wish.read(sentence)
        var out: [String: Any] = ["sentence": sentence, "byModel": byModel, "pro": pro,
                                  "here": [here.coordinate.latitude, here.coordinate.longitude],
                                  "wish": (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(wish))) ?? [:],
                                  "followUp": wish.followUp?.text ?? NSNull()]
        var w = wish
        if w.followUp != nil { w.answer("Sunset") }
        let finder = GemFinder()
        let a = await Asker.answer(w, byModel: byModel, here: here, pro: pro, finder: finder)
        out["osmError"] = finder.osmError ?? NSNull()
        out["found"] = finder.foundCount
        out["photoLog"] = finder.photoLog
        out["searchErrors"] = finder.searchErrors
        out["maxRadius"] = MKLocalPointsOfInterestRequest.maxRadius
        func row(_ g: Gem) async -> [String: Any] {
            ["name": g.name, "kind": g.kind.rawValue, "distance": g.distance, "height": g.height ?? NSNull(), "osm": g.candidate.osm,
             "famous": g.candidate.famous, "photo": g.shot?.source.rawValue ?? NSNull(), "credit": g.shot?.credit ?? NSNull(),
             "colours": g.shot?.colours ?? [], "line": await Line.write(g)]
        }
        out["pick"] = a.pick != nil ? await row(a.pick!) : NSNull()
        out["sky"] = a.sky.map { ["chance": $0.chance.rawValue, "reason": $0.reason] } ?? NSNull()
        var others: [[String: Any]] = []
        for g in a.others.prefix(8) { others.append(await row(g)) }
        out["others"] = others
        out["notes"] = a.notes
        if let pick = a.pick, let plan = await Planner.build(pick, wish: w, sky: a.sky, from: here) {
            let f = Date.FormatStyle(date: .abbreviated, time: .shortened)
            var p: [String: Any] = [:]
            p["moment"] = "\(plan.momentName) \(plan.moment.formatted(f))"
            p["steps"] = plan.steps.map { (s: Plan.Step) -> String in "\(s.time.formatted(f))  \(s.title): \(s.detail)" }
            p["bring"] = plan.bring
            p["weather"] = plan.weather ?? "none"
            p["coffee"] = plan.coffee ?? "none"
            p["parking"] = plan.parking ?? "none"
            p["drivePoints"] = plan.drive.count
            p["walkPoints"] = plan.walk.count
            p["notes"] = plan.notes
            out["plan"] = p
        }
        out["seconds"] = Int(Date.now.timeIntervalSince(start))
        let data = try! JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        print("DUMP " + String(decoding: data, as: UTF8.self))
        exit(0)
    }
}
#endif
