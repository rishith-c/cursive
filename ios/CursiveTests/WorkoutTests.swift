import XCTest
@testable import Cursive

/// A workout gone through without a phone: ticks that come late, a clock that goes back, an app closed in the middle, and
/// every word that is said.
final class WorkoutTests: XCTestCase {
    private let mile = Units.miles.metres, start = Date(timeIntervalSinceReferenceDate: 700_000_000), home = Point(lat: 10, lon: -150)
    private func timed(_ effort: Step.Effort, _ seconds: Double) -> Step { Step(effort: effort, length: .time(seconds)) }
    private func far(_ effort: Step.Effort, _ metres: Double) -> Step { Step(effort: effort, length: .distance(metres)) }
    private func run(_ aim: Workout.Aim) -> Workout { Workout(kind: .run, aim: aim) }
    /// Six times a minute fast and a minute easy, five minutes before and after: 13 steps, 21 minutes.
    private var minutes: Workout {
        .rounds(.run, name: "One minute fast", times: 6, hard: timed(.hard, 60), easy: timed(.easy, 60), warmUp: .time(300), coolDown: .time(300))
    }

    private func seconds(to end: Double, every gap: Double = 1) -> [Double] { Array(stride(from: 0, through: end, by: gap)) }
    /// What is said on the way at an even speed, with a tick at each of these moving seconds.
    private func said(_ w: Workout, _ ticks: [Double], _ units: Units = .miles, speed: Double = 3) -> [Cue] {
        var coach = Coach(w, units: units), out: [Cue] = []
        for t in ticks { out += coach.update(seconds: t, metres: t * speed) }
        return out
    }
    /// "step 3", "mile 1 in 536, 536 in all", "soon", "half", "done".
    private func short(_ c: Cue) -> String {
        switch c {
        case .step(_, let i, _): "step \(i)"
        case .unit(let n, let took, let all): "mile \(n) in \(Int(took.rounded())), \(Int(all.rounded())) in all"
        case .soon: "soon"
        case .half: "half"
        case .done: "done"
        }
    }
    private func steps(_ cues: [Cue]) -> [Int] { cues.compactMap { c -> Int? in if case .step(_, let i, _) = c { return i }; return nil } }

    // MARK: Ticks

    /// The app was asleep, or a pause ended: with ticks minutes apart every step and every mile still comes once, in order,
    /// and with the same times as with a tick every second.
    func testLateTicksLoseNothing() {
        func news(_ ticks: [Double]) -> [String] { said(minutes, ticks).filter { $0 != .soon }.map(short) }
        let all = (0...4).map { "step \($0)" } + ["mile 1 in 536, 536 in all"] + (5...12).map { "step \($0)" } + ["mile 2 in 536, 1073 in all", "done"]
        XCTAssertEqual(news(seconds(to: 1400)), all)
        for ticks in [seconds(to: 1403, every: 61), seconds(to: 1400, every: 140), [3, 299.5, 300.5, 433, 701, 702, 1259, 1400], [0, 1400], [1400]] {
            XCTAssertEqual(news(ticks), all, "\(ticks)")
        }
    }

    /// A step ends where it was meant to, not where the tick landed, so being late never adds up.
    func testAMinuteIsAMinuteHoweverLateTheTicks() throws {
        var coach = Coach(run(.steps((0..<20).map { timed($0 % 2 == 0 ? .hard : .easy, 60) })), units: .miles)
        for t in stride(from: 0.0, to: 1200, by: 7) {
            _ = coach.update(seconds: t, metres: t * 3)
            let now = try XCTUnwrap(coach.now)
            XCTAssertEqual(now.index, Int(t / 60), "at \(t) s"); XCTAssertEqual(now.left, 60 - t.truncatingRemainder(dividingBy: 60), accuracy: 1e-9, "at \(t) s")
        }
    }
    func testADistanceEndsAtItsDistance() throws {
        var coach = Coach(run(.steps(Array(repeating: far(.hard, 400), count: 10))), units: .kilometres)
        for d in stride(from: 0.0, to: 4000, by: 37) {
            _ = coach.update(seconds: d / 3, metres: d)
            let now = try XCTUnwrap(coach.now)
            XCTAssertEqual(now.index, Int(d / 400), "at \(d) m"); XCTAssertEqual(now.left, 400 - d.truncatingRemainder(dividingBy: 400), accuracy: 1e-9, "at \(d) m")
        }
    }
    /// 400 m at 3 m/s end after 133.3 s, wherever the tick lands: the minute and a half after them begins then, and the 400 m
    /// after that where it ends, at 670 m.
    func testATimeAfterADistance() throws {
        var coach = Coach(run(.steps([far(.hard, 400), timed(.easy, 90), far(.hard, 400)])), units: .kilometres)
        _ = coach.update(seconds: 150, metres: 450)
        XCTAssertEqual(try XCTUnwrap(coach.now).left, 90 - (150 - 400.0 / 3), accuracy: 1e-6)
        _ = coach.update(seconds: 240, metres: 720)
        XCTAssertEqual(try XCTUnwrap(coach.now).left, 400 - (720 - 670), accuracy: 1e-6)
    }

    /// Ten minutes at a café are not part of a one minute step: only moving seconds are told.
    func testAPauseIsNotPartOfAStep() {
        var r = Recorder(start: start, kind: .run), coach = Coach(run(.steps([timed(.hard, 60), timed(.easy, 60)])), units: .miles), at: [Int] = []
        for t in 0...800 {
            let now = start + Double(t)
            if t == 30 { r.pause(at: now) } else if t == 630 { r.resume(at: now) }
            r.add(Fix(time: now, point: home.moved(east: 0, north: Double(t) * 3), accuracy: 5))
            if coach.update(seconds: r.moving(at: now), metres: r.distance).contains(where: { $0 != .soon }) { at.append(t) }
        }
        XCTAssertEqual(at, [0, 660, 720]); XCTAssertTrue(coach.done)
    }

    /// Someone stands at a crossing and the recorder pauses by itself: its clock goes back to when they stopped. What was
    /// said meanwhile is not said again, and the step that began meanwhile still gets its whole time once they walk on.
    func testTheClockGoingBackRepeatsNothing() {
        for aim in [Workout.Aim.steps((0..<14).map { timed($0 % 2 == 0 ? .hard : .easy, 45) }), .time(620)] {
            let w = Workout(kind: .walk, aim: aim)
            var r = Recorder(start: start, kind: .walk), coach = Coach(w, units: .miles), north = 0.0, before = 0.0, back = 0.0, heard: [Cue] = []
            r.autoPause = true
            for t in 0...800 {
                let now = start + Double(t)
                if !(300..<420).contains(t) { north += 1.4 }
                r.add(Fix(time: now, point: home.moved(east: 0, north: north), accuracy: 5)); r.tick(at: now)
                let moving = r.moving(at: now)
                heard += coach.update(seconds: moving, metres: r.distance)
                if moving < before { back += before - moving; if let now = coach.now { XCTAssertEqual(now.left, 45) } }
                before = moving
            }
            XCTAssertGreaterThan(back, 20, "the clock never went back, so this shows nothing")
            XCTAssertEqual(steps(heard), Array(w.steps.indices)); XCTAssertEqual(heard.count { $0 == .soon }, w.steps.count)
            XCTAssertEqual(heard.count { $0 == .half }, w.steps.isEmpty ? 1 : 0); XCTAssertEqual(heard.count { $0 == .done }, 1); XCTAssertTrue(coach.done)
        }
    }
    /// Five minutes of a ride without GPS: the clock goes on, and the way in between comes at once when a reading does. The
    /// kilometres in it were ridden in those minutes, not in that one second.
    func testWithoutGPSAKilometreStillTakesItsTime() {
        let ride = Workout(kind: .ride)
        var r = Recorder(start: start, kind: .ride), coach = Coach(ride, units: .kilometres), took: [Double] = [], atOnce = 0
        for t in 0...1200 {
            let now = start + Double(t)
            if !(500..<800).contains(t) { r.add(Fix(time: now, point: home.moved(east: 0, north: Double(t) * 6), accuracy: 5)) }
            r.tick(at: now)
            let cues = coach.update(seconds: r.moving(at: now), metres: r.distance)
            atOnce = max(atOnce, cues.count)
            for case .unit(_, let seconds, _) in cues { took.append(seconds) }
        }
        XCTAssertEqual(took.count, 7); XCTAssertEqual(atOnce, 2, "no two came at once, so this shows nothing")
        for s in took { XCTAssertEqual(s, 1000 / 6, accuracy: 2, "\(took)") }
    }
    /// A hundred seconds at a crossing, six metres before the kilometre: the wait belongs to that kilometre and not to the
    /// next one. The splits page says the same.
    func testAWaitJustBeforeTheKilometreBelongsToIt() {
        var r = Recorder(start: start, kind: .run), coach = Coach(run(.steps(Array(repeating: timed(.steady, 300), count: 3))), units: .kilometres), reached: [Double] = []
        for t in 0...800 {
            let now = start + Double(t), walked = t < 285 ? t : max(284, t - 100)
            r.add(Fix(time: now, point: home.moved(east: 0, north: Double(walked) * 3.5), accuracy: 5)); r.tick(at: now)
            for case .unit(_, _, let total) in coach.update(seconds: r.moving(at: now), metres: r.distance) { reached.append(total) }
        }
        let page = Run(id: UUID(), start: start, mode: "run", name: "", target: nil, r)
        XCTAssertEqual(reached.count, 2); XCTAssertEqual(reached.first ?? 0, 1000 / 3.5 + 100, accuracy: 2)
        for (i, t) in reached.enumerated() { XCTAssertEqual(t, page.time(at: Double(i + 1) * 1000), accuracy: 5) }
    }
    /// The same wait, but the recorder pauses by itself and takes it off the clock: then it is in no kilometre. Nor is it when
    /// the GPS is gone from the pause until well past the line, and the metres and the seconds both come at once. As in the app
    /// nobody tells the coach about the pause.
    func testAWaitTakenOffTheClockIsInNoKilometre() {
        for gone in [370..<370, 370..<450] {
            var r = Recorder(start: start, kind: .run), coach = Coach(run(.open), units: .kilometres), reached: [Double] = []
            r.autoPause = true
            for t in 0...800 {
                let now = start + Double(t), walked = t < 330 ? t : max(330, t - 60)
                if !gone.contains(t) { r.add(Fix(time: now, point: home.moved(east: 0, north: Double(walked) * 3), accuracy: 5)) }
                r.tick(at: now)
                guard !r.paused else { continue }
                for case .unit(_, _, let total) in coach.update(seconds: r.moving(at: now), metres: r.distance) { reached.append(total) }
            }
            let page = Run(id: UUID(), start: start, mode: "run", name: "", target: nil, r)
            XCTAssertLessThan(page.seconds, 780, "it never paused, so this shows nothing"); XCTAssertEqual(reached.count, 2, "\(gone)")
            for (i, t) in reached.enumerated() { XCTAssertEqual(t, page.time(at: Double(i + 1) * 1000), accuracy: 5, "\(gone)") }
        }
    }
    /// Both numbers going to and fro by a little, at every tick.
    func testAWobbleRepeatsNothing() {
        for w in [minutes, run(.distance(2 * mile)), run(.steps(Array(repeating: far(.hard, 400), count: 8)))] {
            var coach = Coach(w, units: .miles), heard: [Cue] = []
            for t in 0...1400 { for by in [0.0, -2, 1, -1] { let t = max(0, Double(t) + by); heard += coach.update(seconds: t, metres: t * 3) } }
            XCTAssertEqual(steps(heard), Array(w.steps.indices)); XCTAssertEqual(heard.count { $0 == .done }, 1)
            XCTAssertEqual(heard.filter { if case .unit = $0 { true } else { false } }.map(short), ["mile 1 in 536, 536 in all", "mile 2 in 536, 1073 in all"])
        }
    }

    /// Written to disk and read again after every tick, a workout goes on as if nothing had happened.
    func testGoingOnFromDisk() throws {
        func copy<T: Codable>(_ v: T) throws -> T { try JSONDecoder().decode(T.self, from: JSONEncoder().encode(v)) }
        let loop = Route(name: "Loop", metres: 3000, points: [home, home.moved(east: 0, north: 100), home], turns: [])
        for w in [minutes, Workout(kind: .hike, aim: .distance(3000), loop: loop), run(.steps([far(.hard, 700), timed(.easy, 45)])), run(.open)] {
            XCTAssertEqual(try copy(w), w)
            var coach = Coach(w, units: .kilometres), heard: [Cue] = []
            for t in seconds(to: 1400, every: 1.7) { heard += coach.update(seconds: t, metres: t * 3); coach = try copy(coach) }
            XCTAssertEqual(heard, said(w, seconds(to: 1400, every: 1.7), .kilometres)); XCTAssertEqual(try copy(heard), heard)
        }
    }

    // MARK: What is said when

    func testAnOpenWorkoutSaysOnlyTheMiles() {
        // No steps, or none that lasts, is an open workout too.
        for w in [run(.open), run(.steps([])), run(.steps([timed(.hard, 0), far(.easy, 0)])), run(.distance(0))] {
            var coach = Coach(w, units: .miles), heard: [Cue] = []
            for t in seconds(to: 1700) { heard += coach.update(seconds: t, metres: t * 3) }
            XCTAssertEqual(heard.map(short), ["mile 1 in 536, 536 in all", "mile 2 in 536, 1073 in all", "mile 3 in 536, 1609 in all"])
            XCTAssertNil(coach.now); XCTAssertNil(coach.next); XCTAssertNil(coach.part); XCTAssertNil(coach.round); XCTAssertFalse(coach.done)
            XCTAssertEqual(w.title(.miles), "Run")
        }
    }
    func testAStepOfNothingIsPassedOver() {
        let w = run(.steps([timed(.warmUp, 0), timed(.hard, 60), timed(.easy, 0), far(.hard, 300), far(.easy, -5), timed(.coolDown, 0)]))
        XCTAssertEqual(Coach(w, units: .miles).now?.index, 1); XCTAssertEqual(Coach(w, units: .miles).next, far(.hard, 300))
        for ticks in [seconds(to: 300), [300]] { XCTAssertEqual(said(w, ticks).filter { $0 != .soon }.map(short), ["step 1", "step 3", "done"]) }
    }
    /// Half way is worth a word only on something long, and never once it is over.
    func testHalfWay() {
        func halves(_ aim: Workout.Aim) -> Int { said(run(aim), seconds(to: 2000)).count { $0 == .half } }
        XCTAssertEqual([.time(600), .distance(1500), .distance(3 * mile)].map(halves), [1, 1, 1])
        XCTAssertEqual([.time(599), .distance(1499), .open, minutes.aim].map(halves), [0, 0, 0, 0])
        XCTAssertEqual(said(run(.time(1800)), [0, 899, 900, 901], speed: 0), [.half])
        XCTAssertEqual(said(run(.time(600)), [0, 700], speed: 1), [.done], "both are behind: only the end is news")
    }
    /// A mile, half way and a step or the end at one moment: first what is behind, then what comes.
    func testWhatFallsOnOneMoment() {
        let pace = mile / 600
        XCTAssertEqual(said(run(.distance(2 * mile)), seconds(to: 1300), speed: pace).map(short), ["mile 1 in 600, 600 in all", "half", "mile 2 in 600, 1200 in all", "done"])
        XCTAssertEqual(said(run(.steps([far(.hard, mile), far(.easy, mile)])), seconds(to: 1300), speed: pace).map(short),
                       ["step 0", "mile 1 in 600, 600 in all", "step 1", "mile 2 in 600, 1200 in all", "done"])
    }
    func testThreeSecondsLeft() {
        var coach = Coach(run(.steps([timed(.hard, 60), far(.easy, 300), timed(.hard, 60)])), units: .miles), at: [Int] = []
        for t in 0...300 { if coach.update(seconds: Double(t), metres: Double(t) * 3).contains(.soon) { at.append(t) } }
        XCTAssertEqual(at, [57, 217], "once for each timed step, never for a distance")
        XCTAssertFalse(said(run(.steps([timed(.hard, 60), far(.easy, 300)])), [0, 75]).contains(.soon), "counted down to what was over")
    }
    func testTheMilesGoOnAfterTheEnd() {
        XCTAssertEqual(said(run(.distance(mile)), seconds(to: 1700)).map(short), ["half", "mile 1 in 536, 536 in all", "done", "mile 2 in 536, 1073 in all", "mile 3 in 536, 1609 in all"])
    }

    // MARK: What the screen shows

    func testTheStepUnderWay() {
        var coach = Coach(minutes, units: .miles)
        func go(to t: Double) { _ = coach.update(seconds: t, metres: t * 3) }
        XCTAssertEqual(coach.now, Coach.Now(index: 0, count: 13, step: timed(.warmUp, 300), left: 300), "the first step is there before the first tick")
        XCTAssertEqual(coach.next, timed(.hard, 60)); XCTAssertNil(coach.round, "no round in the warm-up")
        go(to: 550)
        XCTAssertEqual(coach.now, Coach.Now(index: 5, count: 13, step: timed(.hard, 60), left: 50)); XCTAssertEqual(coach.next, timed(.easy, 60))
        XCTAssertEqual(coach.round?.0, 3); XCTAssertEqual(coach.round?.1, 6)
        go(to: 610)
        XCTAssertEqual(coach.now?.step.effort, .easy); XCTAssertEqual(coach.round?.0, 3, "the easy minute belongs to the fast one before it")
        go(to: 970)
        XCTAssertEqual(coach.now?.step.effort, .coolDown); XCTAssertNil(coach.next); XCTAssertNil(coach.round, "no round in the cool-down")
        go(to: 1300)
        XCTAssertNil(coach.now); XCTAssertNil(coach.next); XCTAssertNil(coach.round); XCTAssertTrue(coach.done); XCTAssertEqual(coach.part, 1)
        XCTAssertNil(Coach(run(.steps([timed(.hard, 60), timed(.easy, 60)])), units: .miles).round, "one hard step is not a repeat")
    }
    /// Rounds need not be hard: three times steady and easy are counted too. One steady mile between two easy ones is no round.
    func testSteadyRoundsAreCounted() {
        func rounds(_ w: Workout, every gap: Double) -> [String] {
            var coach = Coach(w, units: .miles)
            return stride(from: 0, to: w.seconds ?? 0, by: gap).map { _ = coach.update(seconds: $0, metres: 0); return coach.round.map { "\($0.0) of \($0.1)" } ?? "none" }
        }
        let rhythm = Workout.rounds(.hike, name: "", times: 3, hard: timed(.steady, 120), easy: timed(.easy, 60), warmUp: .time(60), coolDown: .time(60))
        XCTAssertEqual(rounds(rhythm, every: 60), ["none", "1 of 3", "1 of 3", "1 of 3", "2 of 3", "2 of 3", "2 of 3", "3 of 3", "3 of 3", "none"])
        XCTAssertEqual(rounds(run(.steps([timed(.easy, 60), timed(.steady, 60), timed(.easy, 60)])), every: 60), ["none", "none", "none"])
        // Where something is hard, only that is counted.
        XCTAssertEqual(rounds(run(.steps([timed(.steady, 60), timed(.hard, 60), timed(.steady, 60), timed(.hard, 60)])), every: 60), ["none", "1 of 2", "1 of 2", "2 of 2"])
    }
    func testHowMuchIsBehind() {
        func part(_ aim: Workout.Aim, at t: Double) -> Double { var c = Coach(run(aim), units: .miles); _ = c.update(seconds: t, metres: t * 3); return c.part ?? -1 }
        XCTAssertEqual(part(.time(1800), at: 450), 0.25, accuracy: 1e-9); XCTAssertEqual(part(.distance(6000), at: 500), 0.25, accuracy: 1e-9)
        XCTAssertEqual(part(minutes.aim, at: 315), 0.25, accuracy: 1e-9, "315 of 1260 seconds")
        XCTAssertEqual(part(.steps([far(.hard, 300), far(.easy, 900)]), at: 200), 0.5, accuracy: 1e-9, "600 of 1200 metres")
        // Times and distances mixed: it only has to go on, from nothing to all.
        let mixed = (0...250).map { part(.steps([timed(.warmUp, 100), far(.hard, 300), timed(.easy, 30)]), at: Double($0)) }
        XCTAssertEqual(mixed.first, 0); XCTAssertEqual(mixed.last, 1); XCTAssertEqual(mixed, mixed.sorted())
    }

    // MARK: What it asks for

    func testRounds() {
        func efforts(_ times: Int, _ warmUp: Step.Length?, _ coolDown: Step.Length?) -> [Step.Effort] {
            Workout.rounds(.run, name: "", times: times, hard: timed(.hard, 60), easy: timed(.easy, 60), warmUp: warmUp, coolDown: coolDown).steps.map(\.effort)
        }
        XCTAssertEqual(efforts(2, .time(300), .time(300)), [.warmUp, .hard, .easy, .hard, .coolDown], "no easy one before the cool-down")
        XCTAssertEqual(efforts(2, nil, nil), [.hard, .easy, .hard, .easy]); XCTAssertEqual(efforts(2, .time(0), .time(0)), [.hard, .easy, .hard, .easy])
        XCTAssertEqual(efforts(0, .time(300), nil), [.warmUp]); XCTAssertEqual(efforts(-1, nil, nil), [])
        XCTAssertEqual(minutes.name, "One minute fast"); XCTAssertEqual(minutes.steps.count, 13); XCTAssertEqual(minutes.seconds, 1260)
    }
    func testMetresAndSecondsInAll() {
        XCTAssertNil(run(.open).metres); XCTAssertNil(run(.open).seconds); XCTAssertEqual(run(.distance(5000)).metres, 5000); XCTAssertNil(run(.distance(5000)).seconds)
        XCTAssertEqual(run(.time(1800)).seconds, 1800); XCTAssertNil(run(.time(1800)).metres)
        XCTAssertEqual(run(.steps([far(.hard, 400), far(.easy, 200)])).metres, 600); XCTAssertNil(minutes.metres)
        let mixed = run(.steps([far(.hard, 400), timed(.easy, 90)])); XCTAssertNil(mixed.metres); XCTAssertNil(mixed.seconds)
        XCTAssertEqual(run(.time(60)).steps, []); XCTAssertEqual(minutes.steps.first, timed(.warmUp, 300))
    }
    /// A loop is as long as it is, whatever was asked for: that is what is counted, and what is said at its end.
    func testALoopIsAsLongAsItIs() {
        let loop = Route(name: "Loop", metres: 3.1 * mile, points: [], turns: [])
        for aim in [Workout.Aim.open, .distance(3 * mile)] {
            let w = Workout(kind: .run, aim: aim, loop: loop)
            XCTAssertEqual(w.metres, 3.1 * mile); XCTAssertEqual(w.title(.miles), "3.1 mi run")
            var coach = Coach(w, units: .miles)
            XCTAssertFalse(coach.update(seconds: 1700, metres: 3.05 * mile).contains(.done)); XCTAssertEqual(coach.update(seconds: 1730, metres: 3.11 * mile), [.done])
            XCTAssertEqual(Cue.done.spoken(w, units: .miles), "3.1 miles. That is your run. Keep going, or finish when you like.")
        }
        let half = Workout(kind: .run, aim: .time(1800), loop: loop); XCTAssertEqual(half.metres, 3.1 * mile); XCTAssertEqual(half.title(.miles), "30 min run")
    }

    // MARK: Words

    func testEveryCueIsSaid() {
        let three = run(.distance(3 * mile))
        func words(_ c: Cue, _ w: Workout? = nil) -> [String?] { let n = c.written(w ?? three, units: .miles); return [c.spoken(w ?? three, units: .miles), n?.title, n?.body] }
        XCTAssertEqual(words(.unit(1, seconds: 551.6, total: 551.6)), ["Mile 1. 9 minutes 12 seconds.", "Mile 1", "9 minutes 12 seconds"])
        XCTAssertEqual(words(.step(timed(.hard, 60), index: 1, count: 13)), ["Fast. 1 minute.", "Fast", "1 minute"])
        XCTAssertEqual(words(.step(far(.easy, mile / 4), index: 2, count: 13)), ["Easy. A quarter mile.", "Easy", "A quarter mile"])
        XCTAssertEqual(words(.soon), [nil, nil, nil])
        XCTAssertEqual(words(.half), ["Half way.", "Half way", "1.5 miles to go"]); XCTAssertEqual(words(.half, run(.time(1800))), ["Half way.", "Half way", "15 minutes to go"])
        XCTAssertEqual(words(.done), ["3 miles. That is your run. Keep going, or finish when you like.", "3 miles", "That is your run. Keep going, or finish when you like."])
        XCTAssertEqual(words(.done, Workout(kind: .hike, aim: .time(3600))).first, "1 hour. That is your hike. Keep going, or finish when you like.")
        // Some steps timed, others a distance: there is no one number for it.
        XCTAssertEqual(words(.done, run(.steps([timed(.hard, 60), far(.easy, 400)]))),
                       ["That is your run. Keep going, or finish when you like.", "That is your run", "Keep going, or finish when you like."])
    }
    /// A ride is told how fast its last mile was, everyone else how long it took; in kilometres where people use them.
    func testMilesAndKilometres() {
        func last(_ kind: OutingKind, _ units: Units, anHour: Double) -> String? {
            let w = Workout(kind: kind); return said(w, seconds(to: 900), units, speed: anHour * units.metres / 3600).last?.spoken(w, units: units)
        }
        XCTAssertEqual(last(.ride, .miles, anHour: 12.4), "Mile 3. 12.4 miles an hour."); XCTAssertEqual(last(.ride, .miles, anHour: 12), "Mile 3. 12 miles an hour.")
        XCTAssertEqual(last(.ride, .kilometres, anHour: 20.3), "Kilometer 5. 20.3 kilometers an hour.")
        XCTAssertEqual(last(.run, .kilometres, anHour: 10), "Kilometer 2. 6 minutes."); XCTAssertEqual(last(.walk, .kilometres, anHour: 5), "Kilometer 1. 12 minutes.")
        XCTAssertEqual(Cue.unit(4, seconds: 3725, total: 9000).spoken(Workout(kind: .hike), units: .miles), "Mile 4. 1 hour 2 minutes 5 seconds.")
    }
    func testDistancesAsPeopleSayThem() {
        func check(_ units: Units, _ all: [(Double, String, String)]) {
            for (m, written, spoken) in all {
                XCTAssertEqual(far(.easy, m).size(units), written)
                XCTAssertEqual(Cue.step(far(.easy, m), index: 0, count: 1).spoken(run(.open), units: units), "Easy. \(spoken).")
            }
        }
        check(.miles, [(0.25, "¼ mi", "A quarter mile"), (0.5, "½ mi", "Half a mile"), (0.75, "¾ mi", "Three quarters of a mile"), (1, "1 mi", "1 mile"), (2, "2 mi", "2 miles"),
                       (0.1, "0.1 mi", "0.1 miles"), (1.5, "1.5 mi", "1.5 miles"), (1.25, "1.25 mi", "1.25 miles"), (3.107, "3.1 mi", "3.1 miles"), (13.109, "13.1 mi", "13.1 miles")]
            .map { ($0.0 * mile, $0.1, $0.2) })
        // Set in round metres, as on a track, it stays in metres, also when it was turned into miles and back; a 5K is a distance
        // like any other.
        check(.miles, [(200, "200 m", "200 meters"), (400, "400 m", "400 meters"), (900 / mile * mile, "900 m", "900 meters"), (5000, "3.1 mi", "3.1 miles")])
        check(.kilometres, [(400, "400 m", "400 meters"), (999.7, "1 km", "1 kilometer"), (1000, "1 km", "1 kilometer"), (1250, "1.25 km", "1.25 kilometers"),
                            (5000, "5 km", "5 kilometers"), (21_097.5, "21.1 km", "21.1 kilometers"), (mile / 4, "402 m", "402 meters")])
    }
    func testTimesAsPeopleSayThem() {
        for (t, written, spoken) in [(1.0, "1 sec", "1 second"), (30, "30 sec", "30 seconds"), (60, "1 min", "1 minute"), (90, "90 sec", "90 seconds"), (119.8, "2 min", "2 minutes"),
                                     (150, "2 min 30 sec", "2 minutes 30 seconds"), (1800, "30 min", "30 minutes"), (3600, "1 hr", "1 hour"), (3660, "1 hr 1 min", "1 hour 1 minute"),
                                     (5400, "1 hr 30 min", "1 hour 30 minutes"), (7200, "2 hr", "2 hours")] {
            XCTAssertEqual(timed(.hard, t).size(.miles), written); XCTAssertEqual(Cue.step(timed(.hard, t), index: 0, count: 1).spoken(run(.open), units: .miles), "Fast. \(spoken).")
        }
    }
    func testTheWordForAStep() {
        func words(_ kind: OutingKind) -> [String] { Step.Effort.allCases.map { timed($0, 60).word(kind) } }
        XCTAssertEqual(words(.run), ["Warm up", "Fast", "Steady", "Easy", "Cool down"]); XCTAssertEqual(words(.ride), words(.run))
        XCTAssertEqual(words(.walk), ["Warm up", "Brisk", "Steady", "Easy", "Cool down"]); XCTAssertEqual(words(.hike), words(.walk))
        // Run and walk: the activity itself changes, so that is what is said.
        XCTAssertEqual([(Step.Effort.hard, OutingKind.run), (.easy, .walk)].map { Step(effort: $0.0, length: .time(60), kind: $0.1).word(.run) }, ["Run", "Walk"])
    }
    func testTitles() {
        XCTAssertEqual([run(.open), run(.distance(3 * mile)), run(.distance(mile / 2)), Workout(kind: .walk, aim: .time(1800)), Workout(kind: .ride, aim: .time(5400)), minutes].map { $0.title(.miles) },
                       ["Run", "3 mi run", "½ mi run", "30 min walk", "1 hr 30 min ride", "One minute fast"])
        XCTAssertEqual(Workout(kind: .hike, aim: .distance(5000)).title(.kilometres), "5 km hike")
        XCTAssertEqual(run(.steps([timed(.hard, 60), timed(.easy, 60)])).title(.miles), "2 min run"); XCTAssertEqual(run(.steps([timed(.hard, 60), far(.easy, 400)])).title(.miles), "Run")
    }
    func testNamesByTheHour() throws {
        var here = Calendar(identifier: .gregorian); here.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        func name(_ h: Int, _ kind: OutingKind = .run) throws -> String { Workout.name(kind, at: try XCTUnwrap(here.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: h, minute: 30))), calendar: here) }
        XCTAssertEqual(try [name(7), name(14, .walk), name(18, .ride), name(22), name(2, .hike)], ["Morning run", "Afternoon walk", "Evening ride", "Night run", "Night hike"])
        XCTAssertEqual(try [3, 4, 11, 12, 16, 17, 20, 21].map { try name($0) },
                       ["Night run", "Morning run", "Morning run", "Afternoon run", "Afternoon run", "Evening run", "Evening run", "Night run"])
    }

    /// A shortcut on the Action button: three miles, half an hour, or just a run.
    func testAShortcutCanHaveAGoal() {
        XCTAssertEqual(StartWorkout.aim(.init(value: 3, unit: .miles), nil), .distance(3 * 1_609.344))
        XCTAssertEqual(StartWorkout.aim(.init(value: 5, unit: .kilometers), .init(value: 30, unit: .minutes)), .distance(5_000))
        XCTAssertEqual(StartWorkout.aim(nil, .init(value: 30, unit: .minutes)), .time(1_800))
        XCTAssertEqual(StartWorkout.aim(nil, nil), .open)
        XCTAssertEqual(StartWorkout.aim(.init(value: 0, unit: .miles), .init(value: 0, unit: .minutes)), .open)
        XCTAssertEqual(StartWorkout.aim(.init(value: .infinity, unit: .miles), nil), .open)
    }
}
