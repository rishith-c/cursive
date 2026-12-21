// Run on a Mac, from ios/:
//   swiftc -swift-version 6 Cursive/Core/*.swift Checks/main.swift -o /tmp/cursive-checks && /tmp/cursive-checks Cursive/Resources/run.json
import Foundation

nonisolated(unsafe) var failed = 0, count = 0
func check(_ what: String, _ ok: Bool, _ got: Any = "") {
    count += 1
    if !ok { failed += 1; print("FAIL  \(what)  got \(got)") }
}
func near(_ a: Double?, _ b: Double, _ e: Double) -> Bool { a.map { abs($0 - b) <= e } ?? false }

let start = Date(timeIntervalSince1970: 1_800_000_000)
let home = Point(lat: 37.77, lon: -122.45)
func fix(_ t: Double, east: Double, north: Double = 0, accuracy: Double = 5) -> Fix {
    Fix(time: start + t, point: home.moved(east: east, north: north), accuracy: accuracy)
}

// Distance and pace: 3 m/s for 10 minutes
var r = Recorder(start: start)
for t in 0...600 { r.add(fix(Double(t), east: Double(t) * 3)) }
check("distance 1800 m", near(r.distance, 1800, 3), r.distance)
check("pace 3 m/s", near(r.pace(at: start + 600), 1 / 3, 0.01), r.pace(at: start + 600) as Any)
check("no climb without a height", r.climb == nil)
check("no heart rate without a reading", r.samples.allSatisfy { $0.heart == nil })

// Bad readings
let d0 = r.distance
check("bad accuracy left out", !r.add(fix(601, east: 1803, accuracy: 60)) && r.distance == d0)
check("invalid accuracy left out", !r.add(fix(601, east: 1803, accuracy: -1)))
check("jump left out", !r.add(fix(602, east: 2600)) && r.distance == d0)
check("old reading left out", !r.add(fix(590, east: 1790)))
check("carries on after a jump", r.add(fix(603, east: 1809)) && near(r.distance, 1809, 3), r.distance)

// Standing still: the reading wanders by up to 2 m
var still = Recorder(start: start)
for t in 0...300 { still.add(fix(Double(t), east: 2 * sin(Double(t)), north: 1.5 * cos(Double(t) * 1.7))); still.tick(at: start + Double(t)) }
check("standing still adds under 30 m in 5 min", still.distance < 30, still.distance)
check("standing still has no pace", still.pace(at: start + 300) == nil)
check("time runs while standing", near(still.samples.last!.t, 300, 5))

// Pause: 100 s run, 60 s pause while walking 200 m, 100 s run
var p = Recorder(start: start)
for t in 0...100 { p.add(fix(Double(t), east: Double(t) * 3)) }
p.pause(at: start + 100)
for t in 101...159 { check("paused reading", !p.add(fix(Double(t), east: 300 + Double(t - 100) * 3.4))) }
check("clock stops in a pause", near(p.moving(at: start + 150), 100, 0.01))
p.resume(at: start + 160)
for t in 160...260 { p.add(fix(Double(t), east: 500 + Double(t - 160) * 3)) }
check("pause leaves distance out", near(p.distance, 600, 3), p.distance)
check("pause leaves time out", near(p.moving(at: start + 260), 200, 0.01))
check("pace after a pause", near(p.pace(at: start + 260), 1 / 3, 0.01))

// No GPS at all
var none = Recorder(start: start)
for t in 0...60 { none.tick(at: start + Double(t)) }
check("without GPS: time only", none.distance == 0 && none.samples.last!.t == 60 && none.pace(at: start + 60) == nil)

// Climb: noise is ignored, 30 m up counts once, going down does not
var c = Recorder(start: start)
for i in 0..<200 { c.rise(to: 0.3 * sin(Double(i)), by: .barometer) }
check("noise is not climb", near(c.climb, 0, 0.01), c.climb as Any)
for i in 0...60 { c.rise(to: Double(i) * 0.5, by: .barometer) }
for i in 0...60 { c.rise(to: 30 - Double(i) * 0.5, by: .barometer) }
check("30 m hill", near(c.climb, 30, 1.2), c.climb as Any)

// Splits at an even pace, with a part at the end
let even = Run(start: start, name: "", samples: (0...400).map { Sample(t: Double($0) * 3, d: Double($0) * 10) })
check("splits", even.splits(1609.344).map(\.seconds) == [483, 483, 234], even.splits(1609.344))
check("splits add up", even.splits(1000).map(\.seconds).reduce(0, +) == 1200)

// The demo matches the approved design exactly
let file = try JSONDecoder().decode(DemoFile.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
let demo = file.run, mi = Units.miles
check("demo time", clock(demo.seconds) == "29:36", clock(demo.seconds))
check("demo distance", mi.distance(demo.metres) == "3.00")
check("demo pace", mi.pace(demo.pace!) == "9:52", mi.pace(demo.pace!))
check("demo heart", Int(demo.heart!.rounded()) == 147, demo.heart!)
check("demo climb", mi.height(demo.climb!) == 177, demo.climb!)
check("demo splits", demo.splits(mi.metres).map { clock(Double($0.seconds)) } == ["10:08", "9:54", "9:34"], demo.splits(mi.metres))
let live = demo.samples[file.liveSample]
check("demo at 1.42", mi.distance(live.d) == "1.42" && clock(live.t) == "14:12" && mi.height(live.climb!) == 97, live)
check("demo zones add up", near(demo.zones(file.zones).reduce(0, +), demo.seconds, 0.01))
let trace = demo.trace()
check("trace", trace.count == 151 && near(trace[71].pace * mi.metres, 595, 1) && near(trace.last!.climb, demo.climb!, 0.01), trace[71])
check("short run has no trace", Run(start: start, name: "", samples: [Sample(t: 0, d: 0)]).trace().isEmpty)

// Guide: 200 m east, left, 300 m north, left, 200 m west, left, 300 m south
let corners = [home, home.moved(east: 200, north: 0), home.moved(east: 200, north: 300), home.moved(east: 0, north: 300), home]
check("left turn", Route.way(corners, at: 200) == .left)
check("right turn", Route.way(corners.reversed(), at: 300) == .right)
check("straight on", Route.way(corners, at: 100) == nil)
var g = Guide(Route(name: "", metres: 1000, points: corners, turns: [200.0, 500, 800].map { Turn(along: $0, way: .left, road: "") }))
g.update(home.moved(east: 100, north: 4))
check("next turn in 100 m", near(g.next?.metres, 100, 2), g.next as Any)
g.update(home.moved(east: 100, north: -90))
check("off the route", g.off)
g.update(home.moved(east: 202, north: 50))
check("back on it", !g.off && near(g.along, 250, 2) && near(g.next?.metres, 250, 2), g.along)
for n in stride(from: 50.0, through: 300, by: 10) { g.update(home.moved(east: 200, north: n)) }
for e in stride(from: 200.0, through: 0, by: -10) { g.update(home.moved(east: e, north: 300)) }
for n in stride(from: 300.0, through: 0, by: -10) { g.update(home.moved(east: 0, north: n)) }
check("finishes the loop", near(g.along, 1000, 5) && g.next == nil, g.along)
var early = Guide(g.route)
early.update(home)
check("start is not the finish", early.along < 10, early.along)

// Sleep and the suggestion
check("two devices, one night", union([(start, start + 100), (start + 50, start + 150), (start + 200, start + 250), (start + 210, start + 220)]) == 200)
check("suggestion", suggest(easy: 5000, for: .better, today: Today()) == 5000)
check("tired is shorter", near(suggest(easy: 5000, for: nil, today: Today(sleep: 5)), 3500, 1))

// Plain words
func parse(_ s: String, mode: String? = nil, mi: Double? = nil, km: Double? = nil, min: Double? = nil) -> Request {
    let r = Request(parsing: s)
    let metres = mi.map { $0 * 1609.344 } ?? km.map { $0 * 1000 }
    check("\"\(s)\" mode", r.mode == mode, r.mode as Any)
    check("\"\(s)\" distance", metres == nil ? r.metres == nil : near(r.metres, metres!, 0.5), r.metres as Any)
    check("\"\(s)\" minutes", r.minutes == min, r.minutes as Any)
    return r
}
_ = parse("hey, I want to go on a 3-mile run", mode: "run", mi: 3)
_ = parse("Take me on a three mile run.", mode: "run", mi: 3)
_ = parse("take me on a 2 mile bike ride", mode: "ride", mi: 2)
_ = parse("5k please", mode: "run", km: 5)
_ = parse("run 5 km", mode: "run", km: 5)
_ = parse("let's jog for twenty-five minutes", mode: "run", min: 25)
_ = parse("I've got half an hour, let's run", mode: "run", min: 30)
_ = parse("an hour and a half on the bike", mode: "ride", min: 90)
_ = parse("1 hour 20 minutes of hiking", mode: "hike", min: 80)
_ = parse("a mile and a half, easy", mi: 1.5)
_ = parse("two and a half miles", mi: 2.5)
_ = parse("3.1 miles", mi: 3.1)
_ = parse("run 3 miles at 9 minutes a mile", mode: "run", mi: 3)
_ = parse("a half marathon", mode: "run", km: 21.0975)
_ = parse("swim laps for 40 mins", mode: "swim", min: 40)
_ = parse("run 5000 miles", mode: "run")
let peak = parse("somewhere scenic with a peak", mode: "hike")
check("peak", peak.scenery == "peak", peak)
check("view", parse("find me a hike to a peak with a really scenic view", mode: "hike").scenery == "peak")
let mario = parse("easy 4 mile run around Golden Gate Park with Mario tomorrow at 7 am", mode: "run", mi: 4)
check("place, friend, time, feel", mario.place == "Golden Gate Park" && mario.with == "Mario" && mario.when == "tomorrow at 7 am" && mario.feel == .easy, mario)
check("water", parse("a run by the river", mode: "run").scenery == "water")
check("trail", parse("trail run, 6 miles", mode: "trail", mi: 6).scenery == nil)
check("friend is not a day", parse("run on Saturday with Anna", mode: "run").with == "Anna")

// A number the model made up is dropped
var invented = Request(); invented.mode = "run"; invented.metres = 8000; invented.place = "Central Park"
let fixed = invented.checked(against: "let's go for a run")
check("invented facts dropped", fixed.metres == nil && fixed.place == nil && fixed.mode == "run", fixed)
check("known numbers", onlyKnownNumbers("You are at 9:55, with 1.58 to go.", facts: "pace 9:55, left 1.58"))
check("unknown number", !onlyKnownNumbers("About 12 minutes left.", facts: "pace 9:55"))
check("unknown number word", !onlyKnownNumbers("About twelve minutes left.", facts: "pace 9:55"))

// One question, only when it matters
let easy = 3 * 1609.344
func ask(_ s: String, _ t: Today = Today()) -> Question? { Question.next(for: Request(parsing: s), easy: easy, today: t, units: .miles) }
check("nothing to ask", ask("3 mile run") == nil)
check("how far", ask("a run")?.answers.map(\.text) == ["2 mi", "3 mi", "4.5 mi"], ask("a run") as Any)
check("slept badly", ask("3 mile run", Today(sleep: 5))?.text == "You slept 5 hours. Make it an easy 2?", ask("3 mile run", Today(sleep: 5)) as Any)
check("already easy", ask("easy 3 mile run", Today(sleep: 5)) == nil)
check("minutes are enough", ask("run 30 minutes") == nil)

for (s, want) in [("how am I doing?", Command.status), ("take me home", .home), ("slower", .slower), ("pause", .pause), ("keep going", .resume), ("I'm done", .finish)] {
    check("command \(s)", Command(parsing: s) == want, Command(parsing: s) as Any)
}
check("not a command", Command(parsing: "what is the capital of France") == nil)

print(failed == 0 ? "All \(count) checks passed" : "\(failed) of \(count) checks failed")
exit(failed == 0 ? 0 : 1)
