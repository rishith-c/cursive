import UIKit
import XCTest

/// iOS's Reduce Motion reaches the first run's environment: what the screen reads is what the simulator is set to.
/// Turn it on first (`xcrun simctl spawn <id> defaults write com.apple.Accessibility ReduceMotionEnabled -bool YES`)
/// and run with TEST_RUNNER_REDUCE=1, which also asserts the setting is on.
@MainActor final class ReduceMotionTests: XCTestCase {
    func testReachesTheFirstRun() throws {
        let want = ProcessInfo.processInfo.environment["REDUCE"]
        try XCTSkipIf(want == nil, "set TEST_RUNNER_REDUCE=1 (or 0) after setting Reduce Motion on the simulator")
        let on = UIAccessibility.isReduceMotionEnabled
        XCTAssertEqual(on, want == "1", "the simulator's Reduce Motion is not what the run expects")
        let app = XCUIApplication()
        app.launchArguments = ["-firstrun", "-firstrunreset", "-fresh", "-osmfixture"]
        app.launch()
        let motion = app.descendants(matching: .any)["firstRun.motion"]
        XCTAssertTrue(motion.waitForExistence(timeout: 15), "no first run")
        print("REDUCE simulator \(on) app \(motion.value as? String ?? "?")")
        XCTAssertEqual(motion.value as? String, on ? "reduced" : "full")
        app.terminate()
    }
}
