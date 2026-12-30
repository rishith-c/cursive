import XCTest
@testable import Cursive

/// The best stretches of one recording, from made-up ways whose times are known.
final class BestsTests: XCTestCase {
    private let home = Point(lat: 37.33, lon: -121.89), start = Date(timeIntervalSince1970: 1_798_000_000)
    /// So many seconds at so many metres a second, and metres up in that time.
    struct Leg { var seconds: Double, speed: Double, up = 0.0 }
    /// A recording of these legs with a reading every `every` seconds, on a straight way to the east.
    private func made(_ kind: OutingKind = .run, _ legs: [Leg], every: Double = 2, points: Bool = true) -> Run {
        var all = [Sample(t: 0, d: 0, climb: 0, height: 0, point: points ? home : nil, at: 0)], t = 0.0, d = 0.0, c = 0.0
        for l in legs {
            let end = t + l.seconds, from = (t: t, d: d, c: c)
            while t < end - 1e-9 {
                t = min(end, t + every)
                let k = (t - from.t) / l.seconds
                d = from.d + l.speed * l.seconds * k; c = from.c + max(0, l.up) * k
                all.append(Sample(t: t, d: d, climb: c, height: c, point: points ? home.moved(east: d, north: 0) : nil, at: t))
            }
        }
        return Run(start: start, mode: kind.rawValue, name: "", samples: all)
    }
    private func seconds(_ s: Stretch, _ r: Run) -> Double { Bests(r)[s]?.seconds ?? 0 }

    func testAnEvenRun() throws {
        let b = Bests(made(.run, [Leg(seconds: 3600, speed: 3)]))
        XCTAssertEqual(try XCTUnwrap(b[.km]).seconds, 1000 / 3, accuracy: 0.01); XCTAssertEqual(try XCTUnwrap(b[.mile]).seconds, 1609.344 / 3, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(b[.km5]).seconds, 5000 / 3, accuracy: 0.01); XCTAssertEqual(try XCTUnwrap(b[.km10]).seconds, 10_000 / 3, accuracy: 0.01)
        XCTAssertNil(b[.mile10], "a ride’s"); XCTAssertNil(b[.km20]); XCTAssertNil(b[.ft500]); XCTAssertNil(b.way)
    }
    /// The five fastest kilometres are found wherever they begin, also between two readings.
    func testTheFastestPart() throws {
        let b = Bests(made(.run, [Leg(seconds: 703, speed: 2.5), Leg(seconds: 1250, speed: 4), Leg(seconds: 611, speed: 2.7)], every: 3.7)), five = try XCTUnwrap(b[.km5])
        XCTAssertEqual(five.seconds, 1250, accuracy: 0.6); XCTAssertEqual(five.end, 1953, accuracy: 0.6, "and when it was done")
        XCTAssertEqual(try XCTUnwrap(b[.mile]).seconds, 1609.344 / 4, accuracy: 0.01)
        XCTAssertNil(b[.km10], "eight and a half kilometres are not ten")
    }
    /// What its own summary calls 5.00 km is long enough, and gets no time for the metres that are missing.
    func testAFewMetresShort() throws {
        XCTAssertEqual(seconds(.km5, made(.run, [Leg(seconds: 1249, speed: 4)])), 1250, accuracy: 0.01); XCTAssertEqual(seconds(.km5, made(.run, [Leg(seconds: 1248, speed: 4)])), 0)
        XCTAssertEqual(seconds(.mile, made(.walk, [Leg(seconds: 1602, speed: 1)])), 1609.344, accuracy: 0.01); XCTAssertEqual(seconds(.mile, made(.walk, [Leg(seconds: 1600, speed: 1)])), 0)
    }
    /// Which sport is timed over what.
    func testTheSports() {
        let far = [Leg(seconds: 9000, speed: 3)]
        for kind in [OutingKind.walk, .hike] { let b = Bests(made(kind, far)); XCTAssertNotNil(b[.mile]); XCTAssertNotNil(b[.km]); XCTAssertNil(b[.km5]); XCTAssertNil(b[.mile10]) }
        let ride = Bests(made(.ride, [Leg(seconds: 4000, speed: 8)]))
        XCTAssertEqual(ride[.mile10]?.seconds ?? 0, 16_093.44 / 8, accuracy: 0.01); XCTAssertEqual(ride[.km20]?.seconds ?? 0, 2500, accuracy: 0.01); XCTAssertNil(ride[.mile]); XCTAssertNil(ride[.km10])
    }

    // MARK: Standing, pauses and gaps

    /// Nobody waits before the start for nothing: the clock of a stretch begins with the first step. Standing in the middle counts.
    func testStanding() throws {
        // Three minutes at the door, 2.5 km, a minute at a light, 2.5 km. The record goes on every five seconds without a reading.
        var all = [Sample(t: 0, d: 0, at: 0), Sample(t: 2, d: 0, point: home, at: 2)], t = 2.0, d = 0.0
        func wait(_ s: Double) { for _ in 0..<Int(s / 5) { t += 5; all.append(Sample(t: t, d: d, at: t)) } }
        func go(_ m: Double) { let to = d + m; while d < to { t += 2; d += 8; all.append(Sample(t: t, d: d, point: home.moved(east: d, north: 0), at: t)) } }
        wait(180); go(2504); wait(60); go(2504)
        let b = Bests(Run(start: start, mode: "run", name: "", samples: all))
        XCTAssertEqual(try XCTUnwrap(b[.km5]).seconds, 1250 + 60, accuracy: 1); XCTAssertEqual(try XCTUnwrap(b[.mile]).seconds, 1609.344 / 4, accuracy: 0.6)
    }
    /// Moving time, as everywhere in the app: a pause stops the clock.
    func testAPause() {
        var r = made(.run, [Leg(seconds: 1300, speed: 4)])
        for i in r.samples.indices where r.samples[i].t > 600 { r.samples[i].at = r.samples[i].t + 900 }
        XCTAssertEqual(seconds(.km5, r), 1250, accuracy: 0.01)
    }
    /// The way through a tunnel arrives at once when it ends. It was not run in a second.
    func testATunnel() {
        var r = made(.run, [Leg(seconds: 2000, speed: 3)])
        for i in r.samples.indices where (900..<1100).contains(r.samples[i].t) { r.samples[i].point = nil; r.samples[i].d = 2700 - 6 }
        let b = Bests(r)
        XCTAssertEqual(b[.km]?.seconds ?? 0, 1000 / 3, accuracy: 0.5); XCTAssertEqual(b[.km5]?.seconds ?? 0, 5000 / 3, accuracy: 1)
        // Half of the only mile is not known: no time for it.
        var short = made(.run, [Leg(seconds: 540, speed: 3)])
        for i in short.samples.indices where (100..<400).contains(short.samples[i].t) { short.samples[i].point = nil; short.samples[i].d = 294 }
        XCTAssertEqual(seconds(.mile, short), 0)
    }

    // MARK: What nobody can do

    /// The recording was left on in the car on the way home. The mile walked before is still the best.
    func testTheCarHome() {
        for speed in [7.5, 11, 25] {
            let b = Bests(made(.hike, [Leg(seconds: 3000, speed: 1.2), Leg(seconds: 1200, speed: 1.5), Leg(seconds: 600, speed: speed)]))
            XCTAssertEqual(b[.mile]?.seconds ?? 0, 1609.344 / 1.5, accuracy: 1, "\(speed)")
        }
        // On a run the same: 14 km/h is a runner, 40 is not.
        let run = Bests(made(.run, [Leg(seconds: 1500, speed: 3.6), Leg(seconds: 400, speed: 11)]))
        XCTAssertEqual(run[.km5]?.seconds ?? 0, 5000 / 3.6, accuracy: 1); XCTAssertEqual(run[.km]?.seconds ?? 0, 1000 / 3.6, accuracy: 1)
    }
    /// The GPS jumped 300 m in ten seconds: whatever goes over it does not count.
    func testAJump() {
        let b = Bests(made(.run, [Leg(seconds: 1000, speed: 3), Leg(seconds: 10, speed: 30), Leg(seconds: 1400, speed: 3)]))
        XCTAssertEqual(b[.km]?.seconds ?? 0, 1000 / 3, accuracy: 0.5); XCTAssertNil(b[.km5], "4.2 km after it are not five")
    }
    /// The world’s records are the line.
    func testNobodyIsThatFast() {
        XCTAssertEqual(seconds(.km5, made(.run, [Leg(seconds: 760, speed: 5000 / 755)])), 755, accuracy: 0.5); XCTAssertEqual(seconds(.km5, made(.run, [Leg(seconds: 760, speed: 5000 / 745)])), 0)
        XCTAssertEqual(seconds(.mile, made(.run, [Leg(seconds: 230, speed: 1609.344 / 225)])), 225, accuracy: 0.5); XCTAssertEqual(seconds(.mile, made(.run, [Leg(seconds: 230, speed: 1609.344 / 221)])), 0)
        XCTAssertEqual(seconds(.km20, made(.ride, [Leg(seconds: 1000, speed: 79 / 3.6)])), 20_000 / (79 / 3.6), accuracy: 0.5); XCTAssertEqual(seconds(.km20, made(.ride, [Leg(seconds: 1000, speed: 81 / 3.6)])), 0)
        // One descent above 80 km/h takes only itself away.
        XCTAssertEqual(seconds(.km20, made(.ride, [Leg(seconds: 2600, speed: 8), Leg(seconds: 60, speed: 24), Leg(seconds: 300, speed: 8)])), 2500, accuracy: 1)
    }

    // MARK: Up

    func testAClimb() throws {
        // 600 m up in an hour and a half, the second half of it twice as steep.
        let b = Bests(made(.hike, [Leg(seconds: 1200, speed: 1.2), Leg(seconds: 3600, speed: 1, up: 200), Leg(seconds: 3600, speed: 0.8, up: 400), Leg(seconds: 3000, speed: 1.4)]))
        XCTAssertEqual(try XCTUnwrap(b[.m300]).seconds, 2700, accuracy: 2); XCTAssertEqual(try XCTUnwrap(b[.m600]).seconds, 7200, accuracy: 4); XCTAssertEqual(try XCTUnwrap(b[.m600]).end, 8400, accuracy: 4)
        XCTAssertEqual(try XCTUnwrap(b[.ft1000]).seconds, 304.8 * 9, accuracy: 2); XCTAssertNil(b[.ft2000], "600 m are 1,969 feet"); XCTAssertNil(b[.m1000])
    }
    /// A run of an hour on flat ground gains 150 m in the end, in small rises. That is no climb.
    func testFlatGroundIsNoClimb() {
        let b = Bests(made(.run, (0..<60).map { Leg(seconds: 60, speed: 3, up: $0 % 2 == 0 ? 6 : -6) }))
        XCTAssertNil(b[.m150]); XCTAssertNil(b[.ft500]); XCTAssertNotNil(b[.km10])
        XCTAssertNotNil(Bests(made(.run, (0..<60).map { Leg(seconds: 60, speed: 3, up: $0 % 2 == 0 ? 12 : -12) }))[.m150], "three in a hundred is one")
    }
    /// 300 m in under six minutes is a lift, or a road.
    func testALift() {
        XCTAssertEqual(seconds(.m300, made(.hike, [Leg(seconds: 380, speed: 1, up: 310)])), 300 * 380 / 310, accuracy: 1); XCTAssertEqual(seconds(.m300, made(.hike, [Leg(seconds: 350, speed: 1, up: 310)])), 0)
        // Up by the gondola and then on foot: only the feet count.
        XCTAssertEqual(seconds(.m150, made(.hike, [Leg(seconds: 400, speed: 4, up: 700), Leg(seconds: 1800, speed: 1, up: 300)])), 900, accuracy: 3)
    }
    /// The first metres of a hill are counted all at once, when it is sure to be one. The time they took is not lost.
    func testTheFootOfAHill() throws {
        var all: [Sample] = []
        for i in 0...300 {
            let t = Double(i) * 10, up = max(0, t - 1000) * 0.1
            all.append(Sample(t: t, d: t, climb: up >= 8 ? up : 0, height: 50 + up, point: home.moved(east: t, north: 0), at: t))
        }
        let b = Bests(Run(start: start, mode: "hike", name: "", samples: all))
        XCTAssertEqual(try XCTUnwrap(b[.m150]).seconds, 1500, accuracy: 15)
    }
    /// A total that another app gives comes with the last sample: nobody climbed it in a second.
    func testAClimbWithoutHeights() {
        var r = made(.hike, [Leg(seconds: 5000, speed: 1)])
        for i in r.samples.indices { r.samples[i].climb = i == r.samples.count - 1 ? 640 : 0; r.samples[i].height = nil }
        let b = Bests(r)
        for s in Stretch.allCases where s.climbs { XCTAssertNil(b[s]) }
        XCTAssertNotNil(b[.mile])
    }

    // MARK: From Apple Health

    private func past(_ kind: OutingKind = .run, minutes: Double, metres: Double, climb: Double? = nil) -> Past {
        Past(id: UUID(), kind: kind, start: start, end: start + minutes * 60, moving: minutes * 60, metres: metres, climb: climb, source: "Garmin")
    }
    func testAWorkoutWithoutItsWay() {
        XCTAssertTrue(Bests(past(minutes: 24, metres: 5000, climb: 200).run(named: "")).isEmpty)
        XCTAssertTrue(Bests(past(minutes: 24, metres: 5000).run(named: "", pulse: (0..<280).map { Pulse(at: start + Double($0) * 5, rate: 150) })).isEmpty)
    }
    func testAWorkoutWithItsWay() throws {
        // Three metres a second for half an hour; the watch says the same.
        let way = (0...1800).map { Dot(at: start + Double($0), point: home.moved(east: Double($0) * 3, north: 0), height: 20) }
        let b = Bests(past(minutes: 30, metres: 5400).run(named: "", way: way))
        XCTAssertEqual(try XCTUnwrap(b[.km5]).seconds, 5000 / 3, accuracy: 12); XCTAssertEqual(try XCTUnwrap(b[.mile]).seconds, 1609.344 / 3, accuracy: 6)
        // An app that says twice as far as its own way: which part was how fast is not known.
        XCTAssertTrue(Bests(past(minutes: 30, metres: 8000).run(named: "", way: way)).isEmpty)
    }
    /// A walk of three hours keeps a thousand samples, many of them without a place. Its best mile is still known.
    func testALongWalkMadeSmaller() throws {
        let way = (0...10_800).map { Dot(at: start + Double($0), point: home.moved(east: Double($0) * 1.2, north: 200 * sin(Double($0) / 400)), height: 20) }
        let run = past(.walk, minutes: 180, metres: 13_600).run(named: "", way: way)
        XCTAssertLessThanOrEqual(run.samples.count, 1_000)
        XCTAssertEqual(try XCTUnwrap(Bests(run)[.mile]).seconds, 1609.344 / (13_600 / 10_800), accuracy: 60)
    }

    // MARK: As the phone records it

    /// Readings that wander by a few metres, a pause by itself, hills by the barometer: within a hundredth of the truth.
    func testARealRecorder() throws {
        var r = Recorder(start: start, kind: .run), seed: UInt64 = 7
        func noise() -> Double { seed = seed &* 6_364_136_223_846_793_005 &+ 1; return (Double(seed >> 33) / Double(1 << 31) - 0.5) * 6 }
        r.autoPause = true
        var x = 0.0
        for t in 0..<2700 {
            // A minute at a light after 15 minutes; from 20 to 30 minutes faster, and up.
            let speed = (900..<960).contains(t) ? 0 : (1200..<1800).contains(t) ? 3.6 : 2.8
            x += speed
            let at = start + Double(t)
            r.rise(to: 10 + max(0, Double(min(t, 1800) - 1200)) * 0.3, by: .barometer, at: at)
            r.add(Fix(time: at, point: home.moved(east: x + noise(), north: noise()), accuracy: 6, motion: .init(speed: speed, course: 90, speedAccuracy: 0.4, courseAccuracy: 3))); r.tick(at: at)
        }
        r.finish(at: start + 2700)
        let run = Run(id: UUID(), start: start, mode: "run", name: "", target: nil, r), b = Bests(run)
        XCTAssertEqual(try XCTUnwrap(b[.mile]).seconds, 1609.344 / 3.6, accuracy: 9); XCTAssertEqual(try XCTUnwrap(b[.km]).seconds, 1000 / 3.6, accuracy: 7)
        XCTAssertEqual(try XCTUnwrap(b[.km5]).seconds, 600 + (5000 - 2160) / 2.8, accuracy: 25); XCTAssertEqual(try XCTUnwrap(b[.m150]).seconds, 500, accuracy: 8)
    }

    // MARK: To a place

    func testTheWayToAPlace() throws {
        let peak = home.moved(east: 3000, north: 0), r = made(.hike, [Leg(seconds: 4000, speed: 1, up: 300)]), way = try XCTUnwrap(Bests(r, to: peak).way)
        XCTAssertEqual(way.seconds, 2800, accuracy: 2, "near is within 200 m"); XCTAssertEqual(way.metres, 2800, accuracy: 2)
        XCTAssertNil(Bests(r, to: home.moved(east: 0, north: 3000)).way, "never there"); XCTAssertNil(Bests(r, to: home.moved(east: 150, north: 0)).way, "began beside it")
        XCTAssertNil(Bests(made(.hike, [Leg(seconds: 300, speed: 12), Leg(seconds: 900, speed: 1)]), to: peak).way, "most of it in the car")
        XCTAssertNil(Bests(made(.hike, [Leg(seconds: 4000, speed: 1)], points: false), to: peak).way)
    }

    // MARK: On disk

    func testKept() throws {
        var b = Bests(made(.run, [Leg(seconds: 3700, speed: 3, up: 400)]), to: home.moved(east: 9000, north: 0))
        XCTAssertNotNil(b.way); XCTAssertNotNil(b[.ft1000])
        let again = try XCTUnwrap(Bests(data: b.data))
        for s in Stretch.allCases { XCTAssertEqual(again[s]?.seconds ?? 0, b[s]?.seconds ?? 0, accuracy: 0.01); XCTAssertEqual(again[s]?.end ?? 0, b[s]?.end ?? 0, accuracy: 0.01) }
        XCTAssertEqual(again.way?.metres ?? 0, b.way!.metres, accuracy: 0.01); XCTAssertEqual(b.data.count, 121, "small: a list reads hundreds")
        XCTAssertEqual(Bests(data: Bests().data), Bests(), "looked at, and nothing there"); XCTAssertTrue(Bests().isEmpty)
        // Of other rules, cut short, or not ours: looked at again.
        var old = b.data; old[0] = 0
        XCTAssertNil(Bests(data: old)); XCTAssertNil(Bests(data: b.data.dropLast())); XCTAssertNil(Bests(data: Data())); XCTAssertNil(Bests(data: Data("{}".utf8)))
        b[.km] = nil; XCTAssertNil(Bests(data: b.data)?[.km])
        // The slice of a larger file begins elsewhere.
        XCTAssertEqual(Bests(data: (Data([9, 9]) + b.data).dropFirst(2))?[.mile]?.seconds ?? 0, b[.mile]!.seconds, accuracy: 0.01)
    }
    func testNothingRecorded() {
        XCTAssertTrue(Bests(Run(start: start, mode: "run", name: "", samples: [])).isEmpty); XCTAssertTrue(Bests(Run(start: start, mode: "run", name: "", samples: [Sample(t: 0, d: 0)]), to: home).isEmpty)
        XCTAssertTrue(Bests(Run(start: start, mode: "?", name: "", samples: [Sample(t: 0, d: 0, point: home), Sample(t: 9, d: 9, point: home)])).isEmpty)
    }
    /// A day out with a reading every second is looked through before anybody notices.
    func testADayOut() {
        let r = made(.hike, [Leg(seconds: 36_000, speed: 1, up: 1200)], every: 1), began = Date()
        XCTAssertNotNil(Bests(r)[.m1000]); XCTAssertLessThan(Date().timeIntervalSince(began), 1.5)
    }
}

/// What is best among all outings, what it beat, and what is never announced.
final class RecordTests: XCTestCase {
    private let calendar = ProgressTests.calendar()
    private func at(_ d: Int, _ hour: Int = 9) -> Date { calendar.date(from: DateComponents(year: 2027, month: 3, day: d, hour: hour))! }
    private func out(_ d: Int, _ kind: OutingKind = .run, metres: Double = 3000, minutes: Double = 30, climb: Double = 0, place: String = "", way: (Double, Double)? = nil, best times: [Stretch: Double] = [:]) -> Effort {
        var b = Bests()
        for (s, t) in times { b[s] = .init(seconds: t, end: t) }
        b.way = way.map { .init(seconds: $0.0, metres: $0.1) }
        return Effort(id: UUID(), start: at(d), end: at(d) + minutes * 60, kind: kind, moving: minutes * 60, metres: metres, climb: climb, placeID: place, reached: !place.isEmpty, bests: b)
    }
    private func all(_ some: [Effort], now: Date? = nil, _ units: Units = .miles) -> [Record] { Record.all(some, now: now ?? at(31), calendar: calendar, units: units, feet: units == .miles) }
    private func one(_ what: Record.What, _ kind: OutingKind = .run, in some: [Record]) -> Record? { some.first { $0.id == .init(what: what, kind: kind) } }

    /// The owner's own example: 2,000 feet in three hours, and the next time in one.
    func testTwoThousandFeet() throws {
        let first = out(1, .hike, metres: 9000, minutes: 200, climb: 620, best: [.ft2000: 10_800]), second = out(9, .hike, metres: 8000, minutes: 80, climb: 615, best: [.ft2000: 3_600])
        let one = try XCTUnwrap(self.one(.stretch(.ft2000), .hike, in: all([first])))
        XCTAssertEqual(one.best.outing, first.id); XCTAssertNil(one.beaten, "the first is the one to beat"); XCTAssertNil(one.gain(.miles, feet: true)); XCTAssertEqual(Record.beaten(by: first.id, all([first])), [])
        let after = all([second, first]), now = try XCTUnwrap(self.one(.stretch(.ft2000), .hike, in: after))
        XCTAssertEqual(now.best.outing, second.id); XCTAssertEqual(now.best.date, at(9)); XCTAssertEqual(now.beaten?.outing, first.id); XCTAssertEqual(now.gain(.miles, feet: true), 7_200)
        XCTAssertEqual(Record.beaten(by: second.id, after), [now], "and nothing else was beaten: it was shorter, quicker and lower"); XCTAssertEqual(Record.beaten(by: first.id, after), [])
    }
    func testAsGoodIsNoRecord() {
        let a = out(1, metres: 5000, minutes: 30, climb: 250, best: [.km5: 1500.4]), b = out(2, metres: 5003, minutes: 30, climb: 250.05, best: [.km5: 1499.6])
        XCTAssertEqual(Record.beaten(by: b.id, all([a, b])), [], "both read 25:00, 3.11 mi and 820 ft"); XCTAssertTrue(all([a, b]).allSatisfy { $0.best.outing == a.id })
        let c = out(3, metres: 5300, minutes: 31, climb: 254, best: [.km5: 1498.4]), won = Record.beaten(by: c.id, all([a, b, c]))
        XCTAssertEqual(won.map(\.what), [.stretch(.km5), .far, .high, .long]); XCTAssertEqual(won.map { $0.beaten?.outing }, [a.id, a.id, a.id, a.id]); XCTAssertEqual(won[0].gain(.miles, feet: true), 2)
        XCTAssertEqual(won[1].gain(.miles, feet: true)! / 1609.344, 0.2, accuracy: 0.0001, "3.3 and 3.1"); XCTAssertEqual(won[2].gain(.miles, feet: true)! / 0.3048, 13, accuracy: 0.0001); XCTAssertEqual(won[3].gain(.miles, feet: true), 60)
    }
    /// The best is the best by whatever it is better. But nobody is told of a longest run by fifty metres, a highest climb by a foot
    /// or a longest walk by ten seconds: the same way measures so differently twice.
    func testByTooLittleToSaySo() {
        let a = out(1, metres: 5000, minutes: 30, climb: 250), b = out(2, metres: 5050, minutes: 30.2, climb: 251), some = all([a, b])
        XCTAssertEqual(some.map(\.what), [.far, .high, .long]); XCTAssertTrue(some.allSatisfy { $0.best.outing == b.id && $0.beaten == nil }); XCTAssertEqual(Record.beaten(by: b.id, some), [])
        // The digits shown differ by a tenth, 3.2 and 3.1, and the ways by less than half of one.
        XCTAssertNil(one(.far, in: all([out(1, metres: 5060), out(2, metres: 5080)]))?.beaten); XCTAssertNotNil(one(.far, in: all([out(1, metres: 5060), out(2, metres: 5160)]))?.beaten)
        // A time that was raced counts to the second.
        XCTAssertEqual(one(.stretch(.km5), in: all([out(1, best: [.km5: 1500]), out(2, best: [.km5: 1499])]))?.gain(.miles, feet: true), 1)
        // In metres and kilometres.
        XCTAssertEqual(one(.far, in: all([out(1, metres: 5000), out(2, metres: 5100)], .kilometres))?.gain(.kilometres, feet: false) ?? 0, 100, accuracy: 0.001)
        XCTAssertNil(one(.high, in: all([out(1, climb: 250), out(2, climb: 252)], .kilometres))?.beaten); XCTAssertEqual(one(.high, in: all([out(1, climb: 250), out(2, climb: 253)], .kilometres))?.gain(.kilometres, feet: false), 3)
    }
    /// A few metres up on the way to the park are no climb.
    func testWhatIsNoClimb() {
        XCTAssertNil(one(.high, in: all([out(1, climb: 149)]))); XCTAssertEqual(one(.high, in: all([out(1, climb: 150)]))?.best.value, 150)
    }
    /// Three in a row: each beat the one before it, and the last one that did holds it.
    func testWhichOneItBeat() {
        let runs = [1600.0, 1550, 1580, 1500].enumerated().map { out($0 + 1, best: [.km5: $1]) }, r = one(.stretch(.km5), in: all(runs.shuffled()))
        XCTAssertEqual(r?.best.outing, runs[3].id); XCTAssertEqual(r?.beaten?.value, 1550); XCTAssertEqual(r?.beaten?.date, at(2))
        // Without it the one before holds it again, and one found later in its place in time changes what was beaten.
        XCTAssertEqual(one(.stretch(.km5), in: all(Array(runs.prefix(3))))?.best.outing, runs[1].id)
        XCTAssertEqual(one(.stretch(.km5), in: all(runs + [out(3, best: [.km5: 1520])]))?.beaten?.value, 1520)
    }
    func testEachSportHasItsOwn() {
        let some = all([out(1, .walk, metres: 9000), out(2, .run, metres: 5000), out(3, .ride, metres: 30_000), out(4, .hike, metres: 8000, climb: 300)])
        XCTAssertTrue(some.allSatisfy { $0.beaten == nil }); XCTAssertEqual(some.filter { $0.what == .far }.map(\.kind), OutingKind.allCases, "in the order of the app")
        XCTAssertEqual(some.map(\.id).count, Set(some.map(\.id)).count); XCTAssertEqual(some.filter { $0.what == .high }.map(\.kind), [.hike], "no height, no record of it")
    }
    func testTheUnitsOfThePhone() {
        let run = out(1, metres: 11_000, best: [.km: 300, .mile: 480, .km5: 1500, .km10: 3000, .ft500: 900, .m150: 890]), walk = out(2, .walk, best: [.km: 700, .mile: 1100]), ride = out(3, .ride, best: [.mile10: 2400, .km20: 3000])
        func times(_ u: Units, _ k: OutingKind) -> [Stretch] { all([run, walk, ride], u).filter { $0.kind == k }.compactMap { if case .stretch(let s) = $0.what { s } else { nil } } }
        XCTAssertEqual(times(.miles, .run), [.km, .mile, .km5, .km10, .ft500]); XCTAssertEqual(times(.kilometres, .run), [.km, .mile, .km5, .km10, .m150])
        XCTAssertEqual(times(.miles, .walk), [.mile]); XCTAssertEqual(times(.kilometres, .walk), [.km]); XCTAssertEqual(times(.miles, .ride), [.mile10]); XCTAssertEqual(times(.kilometres, .ride), [.km20])
        // Miles with metres of height, as in Britain.
        XCTAssertEqual(Record.all([run], now: at(31), calendar: calendar, units: .miles, feet: false).filter { if case .stretch(let s) = $0.what { s.climbs } else { false } }.map(\.what), [.stretch(.m150)])
    }
    /// A place has a record once somebody took the same way there twice. Another start is another way.
    func testTheWayToAPlace() {
        let slow = out(1, .hike, place: "peak", way: (4000, 3900)), quick = out(2, .hike, place: "peak", way: (3500, 4010)), other = out(3, .hike, place: "peak", way: (900, 900)), run = out(4, .run, place: "peak", way: (1800, 3900))
        XCTAssertNil(one(.way(place: "peak", leg: 0), .hike, in: all([slow]))); XCTAssertNil(one(.way(place: "peak", leg: 0), .run, in: all([slow, quick, run])), "nobody ran there twice")
        let some = all([slow, quick, other, run]), r = one(.way(place: "peak", leg: 0), .hike, in: some)
        XCTAssertEqual(r?.best.outing, quick.id); XCTAssertEqual(r?.gain(.miles, feet: true), 500); XCTAssertNil(one(.way(place: "peak", leg: 1), .hike, in: some), "from the car park near the top, once")
        // The first was quicker: it holds the place, and nothing was beaten.
        let held = one(.way(place: "peak", leg: 0), .hike, in: all([out(1, .hike, place: "peak", way: (3000, 3900)), quick]))
        XCTAssertEqual(held?.best.value, 3000); XCTAssertNil(held?.beaten)
        // Not reached, or a workout from anywhere: no place.
        var missed = quick; missed.reached = false
        XCTAssertNil(one(.way(place: "peak", leg: 0), .hike, in: all([slow, missed]))); XCTAssertEqual(all([out(1, way: (900, 900)), out(2, way: (800, 900))]).filter { if case .way = $0.what { true } else { false } }, [])
    }
    /// An outing without its bests yet still has its length and its height.
    func testBeforeAnybodyLooked() {
        var a = out(1, metres: 5000); a.bests = nil
        XCTAssertEqual(all([a]).map(\.what), [.far, .long])
    }
    func testWhatDoesNotCount() {
        XCTAssertEqual(all([out(1, minutes: 0.5)]), []); XCTAssertEqual(all([out(20)], now: at(3)), [], "a wrong clock"); XCTAssertEqual(all([]), [])
    }
    /// The one that says most first, and the latest on top.
    func testTheirOrder() {
        let old = out(1, metres: 9000, minutes: 60, climb: 200, place: "peak", way: (2000, 2000), best: [.km: 330, .mile: 540, .km5: 1700, .ft500: 1200]), new = out(5, metres: 10_000, minutes: 61, climb: 210, place: "peak", way: (1900, 2000), best: [.km: 320, .mile: 530, .km5: 1650, .ft500: 1100])
        let ride = out(9, .ride, metres: 20_000), some = all([old, new, ride])
        XCTAssertEqual(Record.beaten(by: new.id, some).map(\.what), [.stretch(.km5), .stretch(.mile), .stretch(.km), .stretch(.ft500), .way(place: "peak", leg: 0), .far, .high, .long])
        // On a hike the climb says more than a fast mile.
        let hikes = [out(1, .hike, metres: 8000, best: [.mile: 1200, .ft500: 1500]), out(2, .hike, metres: 9000, best: [.mile: 1100, .ft500: 1300])]
        XCTAssertEqual(Record.beaten(by: hikes[1].id, all(hikes)).map(\.what), [.stretch(.ft500), .stretch(.mile), .far])
        let latest = Record.latest(some)
        XCTAssertEqual(latest.prefix(3).map(\.what), [.stretch(.km5), .stretch(.mile), .stretch(.km)], "what was beaten, before the first ride of all"); XCTAssertEqual(latest.last?.kind, .ride); XCTAssertEqual(latest.count, some.count)
    }
    /// What a page says large of a sport, and what fits on a page with other things.
    func testTheFewThatSayMost() {
        let old = out(1, metres: 9000, best: [.km: 330, .mile: 540, .km5: 1700]), new = out(5, metres: 10_000, best: [.km: 320, .mile: 530, .km5: 1650])
        let hikes = [out(2, .hike, metres: 8000, best: [.ft500: 1500, .ft1000: 3300]), out(4, .hike, metres: 7000, best: [.ft500: 1300, .ft1000: 3000])], ride = out(9, .ride, metres: 20_000), some = all([old, new, ride] + hikes)
        XCTAssertEqual(Record.telling(some, .run).map(\.what), [.stretch(.km5), .far]); XCTAssertEqual(Record.telling(some, .hike).map(\.what), [.stretch(.ft1000)], "the longest hike is the first of its kind")
        XCTAssertEqual(Record.telling(some, .ride), []); XCTAssertEqual(Record.telling([], .run), [])
        // Not three from one run while there is a hike to tell of. The first ride of all has beaten nothing.
        XCTAssertEqual(Record.glance(some).map(\.id), [.init(what: .stretch(.km5), kind: .run), .init(what: .stretch(.mile), kind: .run), .init(what: .stretch(.ft1000), kind: .hike)])
        XCTAssertEqual(Record.glance(all([out(1, .hike, best: [.ft500: 900]), ride])).map(\.id), [.init(what: .far, kind: .ride), .init(what: .long, kind: .ride), .init(what: .stretch(.ft500), kind: .hike)])
        XCTAssertEqual(Record.glance(all([old, new])).map(\.what), [.stretch(.km5), .stretch(.mile), .stretch(.km)]); XCTAssertEqual(Record.glance(some, 1).count, 1); XCTAssertEqual(Record.glance([]), [])
    }
}
