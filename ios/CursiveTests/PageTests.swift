@testable import Cursive
import SwiftUI
import XCTest

/// Two pages on top of each other that never equal themselves went round for ever, and the app stood still: `SamePage`.
@MainActor final class PageTests: XCTestCase {
    private var sources: [(name: String, text: String)] {
        get throws {
            let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Cursive")
            return try ["Screens", "Look", "Engine", "Phone", "Feel"].flatMap { folder in
                try FileManager.default.contentsOfDirectory(at: root.appending(path: folder), includingPropertiesForKeys: nil)
                    .filter { $0.pathExtension == "swift" }.map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8)) }
            }
        }
    }

    /// A page with a filtered query, or one that is handed a closure where it is pushed, says itself when it is the same.
    func testEveryPageOverAnotherCanBeCompared() throws {
        let all = try sources, same = Set(all.flatMap { $0.text.matches(of: /struct (\w+): SamePage/).map { String($0.1) } })
        XCTAssertTrue(same.isSuperset(of: ["PlaceView", "SkyScreen", "PlanView", "Saved", "AlertsPage"]), "found \(same.sorted())")
        var forgotten: [String] = []
        for (name, text) in all {
            var page = ""
            for line in text.components(separatedBy: "\n") {
                if let m = line.firstMatch(of: /^(?:private |fileprivate )?struct (\w+)/) { page = String(m.1) }
                if line.contains("@Query(filter:"), !same.contains(page) { forgotten.append("\(name): \(page) has a filtered query") }
                guard line.contains("navigationDestination(") || line.contains("NavigationLink {"), let start = line.firstIndex(of: "{") else { continue }
                // What is pushed, up to the label of a link.
                let pushed = line[line.index(after: start)...].components(separatedBy: "} label:")[0]
                for m in pushed.matches(of: /\b([A-Z]\w+)\([^{}]*\) \{/) where !same.contains(String(m.1)) && String(m.1) != "Binding" { forgotten.append("\(name): \(m.1) is handed a closure") }
            }
        }
        XCTAssertEqual(forgotten, [])
    }

    func testTheSamePageMadeAnew() {
        let finder = Finder(), gem = Gem(candidate: Candidate(id: "a", name: "East Peak", kind: .peak, metres: 0, latitude: 37.9293, longitude: -122.5776))
        var other = gem; other.area = "Elsewhere"
        XCTAssertEqual(PlaceView(gem: gem, finder: finder), PlaceView(gem: gem, finder: finder))
        XCTAssertNotEqual(PlaceView(gem: gem, finder: finder), PlaceView(gem: other, finder: finder), "news about the place is shown")
        XCTAssertNotEqual(PlaceView(gem: gem, finder: finder), PlaceView(gem: gem, finder: Finder()))
        let t = Date(timeIntervalSinceReferenceDate: 820_000_000)
        var got: Date?
        XCTAssertEqual(SkyScreen(gem: gem, at: t, wish: Wish()) { got = $0 }, SkyScreen(gem: gem, at: t, wish: Wish()) { _ in })
        XCTAssertNotEqual(SkyScreen(gem: gem, at: t, wish: Wish()) { got = $0 }, SkyScreen(gem: gem, at: t + 60, wish: Wish()) { got = $0 })
        XCTAssertNil(got)
        XCTAssertEqual(Saved(finder: finder), Saved(finder: finder))
        XCTAssertEqual(AlertsPage(), AlertsPage())
    }
}
