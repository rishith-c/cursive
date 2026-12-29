import HealthKit
import XCTest
@testable import Cursive

/// The real Health store of this simulator. Only where Cursive may write to it: open Cursive there, tap Start and allow it once.
@MainActor final class HealthStoreTests: XCTestCase {
    /// Everybody pauses before finishing: that wait is no running, and the pace in Health is the pace in Cursive.
    func testTheTimeInHealthIsTheTimeOnTheMove() async throws {
        let health = Health()
        try XCTSkipUnless(health.writing == .allowed, "Cursive may not write to Health on this simulator")
        let start = Date.now - 7_200
        var r = Recorder(start: start, kind: .run)
        func run(_ seconds: ClosedRange<Int>) { for t in seconds { r.add(Fix(time: start + Double(t), point: Fake.top.moved(east: 0, north: Double(t) * 3), accuracy: 5)) } }
        run(0...600); r.pause(at: start + 600)
        r.resume(at: start + 900); run(900...1_200); r.pause(at: start + 1_200)
        r.finish(at: start + 3_000)
        let made = Run(id: UUID(), start: start, mode: "run", name: "Morning run", target: nil, r)
        try await health.write(made)
        let kept = try await health.workouts(of: made.id)
        addTeardownBlock { try? await HKHealthStore().delete(kept) }
        let one = try XCTUnwrap(kept.first)
        XCTAssertEqual(kept.count, 1)
        XCTAssertEqual(one.duration, made.seconds, accuracy: 2)
        XCTAssertEqual(one.duration, 900, accuracy: 5, "ten minutes and five, without the wait in between and the one at the end")
        let far = one.statistics(for: HKQuantityType(.distanceWalkingRunning))?.sumQuantity()?.doubleValue(for: .meter())
        XCTAssertEqual(far ?? 0, made.metres, accuracy: 20)
        let way = try await health.route(of: one)
        XCTAssertGreaterThan(way.count, 100)
        // Written once more it stays one.
        try await health.write(made)
        let again = try await health.workouts(of: made.id)
        XCTAssertEqual(again.count, 1)
    }
}
