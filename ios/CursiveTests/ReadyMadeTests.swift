import XCTest
@testable import Cursive

/// The Workouts page without its screens: the ready-made workouts add up to what they say, an amount moves in its steps and
/// stays within its limits, what was set up is kept for each sport, and loops come in the right order.
final class ReadyMadeTests: XCTestCase {
    private let mile = Units.miles.metres

    // MARK: Ready-made

    /// Name, total and steps, exactly as they were drawn.
    func testTheWorkoutsAreTheOnesDrawn() {
        func list(_ kind: OutingKind, _ units: Units = .miles) -> [String] {
            ReadyMade.all(kind, units).map { w in
                "\(w.name ?? "?") · \(w.whole?.written(units) ?? "?") — " + w.parts.map {
                    switch $0 {
                    case .step(let s): Self.words(s, kind, units)
                    case .rounds(let n, let two): "\(n) × (\(two.map { Self.words($0, kind, units) }.joined(separator: ", ")))"
                    }
                }.joined(separator: ", ")
            }
        }
        XCTAssertEqual(list(.run), ["Run and walk · 24 min — walk 3 min, 6 × (run 2 min, walk 1 min), walk 3 min",
                                    "Six pickups · 22 min — easy 5 min, 6 × (fast 1 min, easy 1 min), easy 5 min",
                                    "Three miles · 3 mi — easy 1 mi, steady 1 mi, easy 1 mi"])
        XCTAssertEqual(list(.run, .kilometres).last, "Five kilometres · 5 km — easy 1 km, steady 3 km, easy 1 km")
        XCTAssertEqual(list(.walk), ["Brisk walk · 18 min — easy 3 min, 4 × (brisk 2 min, easy 1 min), easy 3 min"])
        XCTAssertEqual(list(.hike), ["Trail rhythm · 40 min — easy 5 min, 3 × (steady 8 min, easy 2 min), easy 5 min"])
        XCTAssertEqual(list(.ride), ["Steady spin · 30 min — easy 5 min, 4 × (steady 3 min, easy 2 min), easy 5 min"])
    }
    /// As the page says them: the first and the last part are easy ones there.
    private static func words(_ s: Step, _ kind: OutingKind, _ units: Units) -> String {
        "\(Step(effort: s.effort == .warmUp || s.effort == .coolDown ? .easy : s.effort, length: s.length, kind: s.kind).word(kind).lowercased()) \(s.size(units))"
    }

    func testEveryStepCountsAndTheSumIsTheTotal() {
        for units in Units.allCases {
            for kind in OutingKind.allCases {
                XCTAssertFalse(ReadyMade.all(kind, units).isEmpty)
                for w in ReadyMade.all(kind, units) {
                    XCTAssertEqual(w.kind, kind); XCTAssertNil(w.loop); XCTAssertNotNil(w.name)
                    XCTAssertTrue(w.steps.allSatisfy(\.length.counts), "\(w.name!)")
                    XCTAssertEqual(w.steps.reduce(0) { $0 + $1.length.value }, w.whole?.value ?? 0, accuracy: 0.001, "\(w.name!)")
                }
            }
        }
    }

    /// Gone through second by second: each step is said once, and the end comes at the total.
    func testTheyRunToTheirEnd() {
        for w in OutingKind.allCases.flatMap({ ReadyMade.all($0, .miles) }) {
            var coach = Coach(w, units: .miles), steps: [Int] = [], done = -1.0
            for t in 0...3600 {
                for cue in coach.update(seconds: Double(t), metres: Double(t) * 3) {
                    if case .step(_, let i, _) = cue { steps.append(i) }
                    if cue == .done { done = Double(t) }
                }
            }
            XCTAssertEqual(steps, Array(w.steps.indices), "\(w.name!)")
            XCTAssertEqual(done, w.seconds ?? (w.metres! / 3).rounded(.up), "\(w.name!)")
        }
    }
    /// The screen counts the fast ones, and only while the rounds last.
    func testSixPickupsAreCounted() {
        let w = ReadyMade.all(.run, .miles)[1]
        var coach = Coach(w, units: .miles), rounds: [String] = []
        for t in stride(from: 0.0, to: 22 * 60, by: 60) { _ = coach.update(seconds: t, metres: 0); rounds.append(coach.round.map { "\($0.0)/\($0.1)" } ?? "-") }
        XCTAssertEqual(rounds, Array(repeating: "-", count: 5) + (1...6).flatMap { ["\($0)/6", "\($0)/6"] } + Array(repeating: "-", count: 5))
    }

    func testOnlyWhatRepeatsIsPutTogether() {
        func s(_ m: Double) -> Step { Step(effort: .easy, length: .time(m)) }
        func parts(_ lengths: [Double]) -> [Workout.Part] { Workout(kind: .run, aim: .steps(lengths.map(s))).parts }
        XCTAssertEqual(parts([1, 2, 1]), [.step(s(1)), .step(s(2)), .step(s(1))])
        XCTAssertEqual(parts([9, 1, 2, 1, 2, 1, 9]), [.step(s(9)), .rounds(2, [s(1), s(2)]), .step(s(1)), .step(s(9))])
        XCTAssertEqual(parts([]), [])
    }

    // MARK: Setting one up

    func testAnAmountMovesInItsSteps() {
        let mi = WorkoutSetup.scale(.distance, .miles), km = WorkoutSetup.scale(.distance, .kilometres), time = WorkoutSetup.scale(.time, .miles)
        XCTAssertEqual(mi.moved(3, 1), 3.25); XCTAssertEqual(mi.moved(3, -1), 2.75); XCTAssertEqual(mi.moved(3, 0), 3)
        XCTAssertEqual(km.moved(5, 2), 6); XCTAssertEqual(time.moved(30, -3), 15)
        // Beside an amount that was typed stand the next whole steps.
        XCTAssertEqual(mi.moved(3.11, 1), 3.25); XCTAssertEqual(mi.moved(3.11, -1), 3); XCTAssertEqual(mi.moved(3.11, 0), 3.11)
        XCTAssertEqual(time.moved(47, 1), 50); XCTAssertEqual(time.moved(47, -1), 45)
        // No further than makes sense, however far the finger goes.
        XCTAssertEqual(mi.moved(1, -40), 0.25); XCTAssertEqual(mi.moved(99, 40), 100); XCTAssertEqual(time.moved(30, -40), 5); XCTAssertEqual(time.moved(700, 40), 720)
        // A step up and one down is where it began, all the way along.
        for n in 1..<400 { let v = Double(n) * 0.25; XCTAssertEqual(mi.moved(mi.moved(v, 1), -1), v, accuracy: 1e-9) }
    }
    func testAnAmountIsHeldWithinItsLimits() {
        var s = WorkoutSetup.usual(.run, .miles); s.aim = .distance
        XCTAssertEqual(s.with(0.01, .miles).metres, 0.25 * mile, accuracy: 0.001); XCTAssertEqual(s.with(400, .miles).metres, 100 * mile, accuracy: 0.001)
        XCTAssertEqual(s.with(6.2, .miles).seconds, s.seconds)
        s.aim = .time
        XCTAssertEqual(s.with(1, .miles).seconds, 300); XCTAssertEqual(s.with(5000, .miles).seconds, 12 * 3600); XCTAssertEqual(s.with(45, .miles).metres, s.metres)
        s.aim = .open
        XCTAssertEqual(s.with(45, .miles), s)
    }
    func testWhatIsTyped() {
        XCTAssertEqual(WorkoutSetup.typed("3.1"), 3.1); XCTAssertEqual(WorkoutSetup.typed("3,1"), 3.1); XCTAssertEqual(WorkoutSetup.typed(" 12 "), 12)
        XCTAssertEqual(WorkoutSetup.typed("13.1094"), 13.11)
        for nothing in ["", ".", "0", "-3", "abc", "1.2.3", "inf", "nan"] { XCTAssertNil(WorkoutSetup.typed(nothing), nothing) }
    }
    func testHowAnAmountIsWritten() {
        func words(_ aim: WorkoutSetup.Aim, _ v: Double, _ units: Units = .miles) -> String {
            var s = WorkoutSetup.usual(.run, units); s.aim = aim
            return s.with(v, units).words(units).map { "\($0.value) \($0.unit)" } ?? "none"
        }
        XCTAssertEqual([3, 3.25, 13.11, 0.25, 100].map { words(.distance, $0) }, ["3 mi", "3.25 mi", "13.11 mi", "0.25 mi", "100 mi"])
        XCTAssertEqual([5, 7.5, 21.1].map { words(.distance, $0, .kilometres) }, ["5 km", "7.5 km", "21.1 km"])
        XCTAssertEqual([5, 30, 115, 120, 125, 720].map { words(.time, $0) }, ["5 min", "30 min", "115 min", "2 hr", "2:05 hr", "12 hr"])
        XCTAssertEqual(words(.open, 3), "none")
        var s = WorkoutSetup.usual(.run, .miles); XCTAssertNil(s.spoken(.miles))
        s.aim = .distance; XCTAssertEqual(s.spoken(.miles), "3 miles")
        s.aim = .time; XCTAssertEqual(s.with(150, .miles).spoken(.miles), "2 hours 30 minutes")
    }
    func testTheWorkoutIsWhatStandsThere() {
        var s = WorkoutSetup.usual(.walk, .kilometres)
        XCTAssertEqual(s.workout(.walk), Workout(kind: .walk))
        s.aim = .distance; XCTAssertEqual(s.workout(.walk), Workout(kind: .walk, aim: .distance(3000)))
        s.aim = .time; XCTAssertEqual(s.workout(.walk), Workout(kind: .walk, aim: .time(1800)))
    }
    /// What the page starts with is within its own limits, in both units.
    func testTheUsualAmountsAreWholeSteps() {
        for units in Units.allCases {
            for kind in OutingKind.allCases {
                for aim in [WorkoutSetup.Aim.distance, .time] {
                    var s = WorkoutSetup.usual(kind, units); XCTAssertEqual(s.aim, .open); s.aim = aim
                    let v = s.amount(units)!, steps = v / s.scale(units).step
                    XCTAssertTrue(s.scale(units).range.contains(v)); XCTAssertEqual(steps, steps.rounded(), accuracy: 1e-9)
                }
            }
        }
    }

    // MARK: Kept

    private func store() -> UserDefaults { let name = "ReadyMadeTests"; let d = UserDefaults(suiteName: name)!; d.removePersistentDomain(forName: name); return d }

    /// Each sport keeps its own aim and both of its amounts.
    func testEachSportKeepsItsOwn() {
        let d = store()
        XCTAssertEqual(WorkoutSetup.kept(.run, .miles, in: d), .usual(.run, .miles))
        var run = WorkoutSetup.usual(.run, .miles); run.aim = .distance; run = run.with(6, .miles); run.aim = .time; run = run.with(45, .miles); run.keep(.run, in: d)
        var ride = WorkoutSetup.usual(.ride, .miles); ride.aim = .distance; ride.keep(.ride, in: d)
        let kept = WorkoutSetup.kept(.run, .miles, in: d)
        XCTAssertEqual(kept.aim, .time); XCTAssertEqual(kept.seconds, 2700); XCTAssertEqual(kept.metres, 6 * mile, accuracy: 0.001)
        XCTAssertEqual(WorkoutSetup.kept(.ride, .miles, in: d).aim, .distance)
        XCTAssertEqual(WorkoutSetup.kept(.walk, .miles, in: d), .usual(.walk, .miles))
    }
    /// "3 mile run" on Home opens the page with it. The time that was set before is still there.
    func testWhatWasAskedForInWordsStandsThere() {
        let d = store()
        var was = WorkoutSetup.usual(.run, .miles); was.aim = .time; was = was.with(50, .miles); was.keep(.run, in: d)
        WorkoutDraft.prepare(.run, metres: 3 * mile, seconds: nil, in: d)
        var now = WorkoutSetup.kept(.run, .miles, in: d)
        XCTAssertEqual(d.string(forKey: "sport"), "run"); XCTAssertEqual(now.aim, .distance); XCTAssertEqual(now.metres, 3 * mile, accuracy: 0.001); XCTAssertEqual(now.seconds, 3000)
        WorkoutDraft.prepare(.walk, metres: nil, seconds: 1200, in: d)
        now = .kept(.walk, .miles, in: d)
        XCTAssertEqual(d.string(forKey: "sport"), "walk"); XCTAssertEqual(now.aim, .time); XCTAssertEqual(now.seconds, 1200)
        // Only a sport: what was last set up for it stands.
        WorkoutDraft.prepare(.run, metres: nil, seconds: nil, in: d)
        XCTAssertEqual(d.string(forKey: "sport"), "run"); XCTAssertEqual(WorkoutSetup.kept(.run, .miles, in: d).aim, .distance)
        // Five kilometres stay five kilometres on a phone that counts miles, and nothing is longer than can be set.
        WorkoutDraft.prepare(.run, metres: 5000, seconds: nil, in: d)
        XCTAssertEqual(WorkoutSetup.kept(.run, .miles, in: d).words(.miles)?.value, "3.11")
        WorkoutDraft.prepare(.run, metres: 900_000, seconds: nil, in: d)
        XCTAssertEqual(WorkoutSetup.kept(.run, .miles, in: d).metres, 100 * mile, accuracy: 0.001)
        WorkoutDraft.prepare(.run, metres: -5, seconds: nil, in: d)
        XCTAssertEqual(WorkoutSetup.kept(.run, .miles, in: d).metres, 100 * mile, accuracy: 0.001)
    }

    // MARK: Loops

    private let home = Point(lat: 10, lon: -150)
    private func way(_ corners: [(Double, Double)]) -> [Point] { corners.map { home.moved(east: $0.0, north: $0.1) } }
    /// A square that sets out to one side: 1 east, -1 west; so long on each side.
    private func square(_ side: Double, _ to: Double = 1, up: Double = 1) -> Route {
        Routes.made(way([(0, 0), (side * to, 0), (side * to, side * up), (0, side * up), (0, 0)]), [], name: "")
    }

    func testTheClosestLoopComesFirstButTheOneLookedAtStays() {
        var l = Loops(home: home, asked: 4000)
        XCTAssertNil(l.one)
        l.add(square(1200)); XCTAssertEqual(l.one?.metres ?? 0, 4800, accuracy: 5)
        // A closer one is found while the first is on the screen: it stands beside it, not in its place.
        l.add(square(1010, -1)); XCTAssertEqual(l.at, 0); XCTAssertEqual(l.one?.metres ?? 0, 4800, accuracy: 5)
        l.at = 1
        l.add(square(1100, 1, up: -1)); XCTAssertEqual(l.at, 1); XCTAssertEqual(l.one?.metres ?? 0, 4040, accuracy: 5); XCTAssertEqual(l.all.count, 3); XCTAssertTrue(l.finished)
        // Opened again, the closest is the first.
        l.restart()
        XCTAssertEqual(l.at, 0); XCTAssertEqual(l.all.map { ($0.metres / 10).rounded() * 10 }, [4040, 4400, 4800])
    }
    func testAnAnswerWithNoLoopCountsToo() {
        var l = Loops(home: home, asked: 4000)
        l.add(nil); l.add(square(1000)); XCTAssertEqual(l.tried, 2); XCTAssertEqual(l.all.count, 1); XCTAssertFalse(l.finished)
        l.add(square(1004)); XCTAssertEqual(l.all.count, 1, "the same way twice"); XCTAssertTrue(l.finished)
        // The same distance from the same place is not asked for again; another is.
        XCTAssertTrue(l.fits(home.moved(east: 20, north: 20), 4000)); XCTAssertFalse(l.fits(home.moved(east: 300, north: 0), 4000)); XCTAssertFalse(l.fits(home, 4400))
    }
    func testTheSameWayIsTheSameWhicheverWayRound() {
        let a = square(1000), round = Route(name: "Another name", metres: a.metres, points: a.points.reversed(), turns: [])
        XCTAssertTrue(Routes.same(a, round)); XCTAssertTrue(Routes.same(a, square(1010)))
        XCTAssertFalse(Routes.same(a, square(1000, -1))); XCTAssertFalse(Routes.same(a, square(1400)))
    }

    /// Apple leads through a place in a side street: 200 m in and out again. The loop goes past it.
    func testASideStreetInAndOutIsLeftOut() {
        // East, 200 m up a side street at 1000 m and back, on to the corner at 1500 m, up, and home.
        let points = way([(0, 0), (1000, 0), (1000, 200), (1000, 0), (1500, 0), (1500, 800), (0, 800), (0, 0)])
        let said = [Routes.Said(along: 1000, words: "Take a left onto Dead End"), .init(along: 1400, words: "Take a left onto Long Road"), .init(along: 1900, words: "Take a left onto 5th Ave")]
        let r = Routes.made(points, said, bends: [1200], name: "")
        XCTAssertEqual(r.metres, 4600, accuracy: 10)
        // Straight on past the side street: nothing to say there. The corner has moved up by what was left out.
        XCTAssertEqual(r.turns.map(\.road), ["5th Ave"]); XCTAssertEqual(r.turns.first?.along ?? 0, 1500, accuracy: 10); XCTAssertEqual(r.turns.first?.way, .left)
        XCTAssertLessThan(r.points.map { home.offset(from: $0).y }.map(abs).filter { $0 > 20 && $0 < 780 }.count, 1, "still goes in")
    }
    /// The same where the way turns off at the mouth of that street: one turn, with the name of the road it goes on.
    func testTheTurnAtTheMouthHasTheRightName() {
        // East to 1000 m, on for 150 m to the place and back, then up.
        let points = way([(0, 0), (1000, 0), (1150, 0), (1000, 0), (1000, 900), (0, 900), (0, 0)])
        let said = [Routes.Said(along: 1300, words: "Take a right onto North Road"), .init(along: 2200, words: "Take a left onto the path")]
        let r = Routes.made(points, said, bends: [1150], name: "")
        XCTAssertEqual(r.metres, 3800, accuracy: 10)
        XCTAssertEqual(r.turns.map(\.way), [.left, .left]); XCTAssertEqual(r.turns.map(\.road), ["North Road", ""])
        for (turn, at) in zip(r.turns, [1000.0, 1900]) { XCTAssertEqual(turn.along, at, accuracy: 10) }
    }
    /// A place on the way itself, or at a corner of it, takes nothing away.
    func testAWayThatGoesOnIsLeftAlone() {
        let points = way([(0, 0), (1000, 0), (1000, 1000), (0, 1000), (0, 0)])
        for bend in [500.0, 1000, 2000, 2700] { XCTAssertEqual(Routes.made(points, [], bends: [bend], name: "").metres, 4000, accuracy: 5, "\(bend)") }
    }
    /// The loop is drawn at an even pace, however its points lie.
    func testALineGrowsByItsMetres() {
        let line = Measured(way([(0, 0), (900, 0), (910, 0), (920, 0), (1000, 0)]))
        XCTAssertEqual(line.length, 1000, accuracy: 1)
        for part in [0.0, 0.25, 0.905, 0.99] { XCTAssertEqual(Measured(line.first(part)).length, 1000 * part, accuracy: 1, "\(part)") }
        XCTAssertEqual(line.first(1), line.points); XCTAssertEqual(line.first(0.5).count, 2)
    }
    func testTheRoadAppleNames() {
        XCTAssertEqual(["Take a right onto 5th Ave", "Take a slight left turn onto Friedrichstraße", "Start on Franziskanerstraße", "Turn left on Main St toward Downtown"].map(Routes.road), ["5th Ave", "Friedrichstraße", "Franziskanerstraße", "Main St"])
        XCTAssertEqual(["Take a left", "Take a right onto the path", "The destination is on your right", "Walk through the tunnel", ""].map(Routes.road), ["", "", "", "", ""])
    }
}
