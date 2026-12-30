import XCTest
@testable import Cursive

/// What opens a look, what stays, and what the phone wears.
@MainActor final class WardrobeTests: XCTestCase {
    private var store = UserDefaults.standard
    override func setUp() { store = UserDefaults(suiteName: "wardrobe-test")!; store.removePersistentDomain(forName: "wardrobe-test") }
    override func tearDown() { store.removePersistentDomain(forName: "wardrobe-test") }

    /// A phone that takes every icon, or none.
    private final class Pocket { var name: String?; var asked = 0; var says = true }
    private func phone(_ p: Pocket) -> Wardrobe.Phone {
        .init(worn: { p.name }) { new in p.asked += 1; guard p.says else { throw CocoaError(.featureUnsupported) }; p.name = new }
    }
    private func wardrobe(_ p: Pocket = Pocket()) -> Wardrobe { Wardrobe(store, phone: phone(p)) }

    private let noon = Date(timeIntervalSince1970: 1_803_931_200), here = Point(lat: 37.8, lon: -122.4)
    private func out(_ hours: Double = 0, minutes: Double = 30, at: Point? = Point(lat: 37.8, lon: -122.4)) -> Effort {
        Effort(id: UUID(), start: noon + hours * 3600, end: noon + hours * 3600 + minutes * 60, kind: .hike, moving: minutes * 60, metres: 3000, at: at)
    }
    private func award(_ badge: Badge, by outing: UUID? = nil, _ amount: Double = 0) -> Award {
        Award(badge: badge, earned: outing.map { .init(outing: $0, date: noon, moment: .finish) }, amount: outing == nil ? amount : badge.target)
    }
    /// Day everywhere, or night. One line each: two closures in one `let` were compiled into the first one (Xcode 27.2).
    private let day: Wardrobe.High = { _, _ in 30 }
    private let night: Wardrobe.High = { _, _ in -20 }

    func testSixAreThereFromTheStart() {
        let w = wardrobe()
        XCTAssertEqual(Theme.free, [.sky, .pearl, .midnight, .graphite, .rose, .mint])
        XCTAssertEqual(Theme.offered.filter(w.has), Theme.free); XCTAssertEqual(w.count, 6)
        XCTAssertEqual(w.icon, .sky); XCTAssertEqual(w.background, .sky); XCTAssertNil(Theme.sky.icon)
    }
    /// Each badge opens one look of its own, and what is offered can be had.
    func testEachBadgeHasItsLook() {
        XCTAssertEqual(Badge.allCases.compactMap(Theme.of).count, Badge.allCases.count, "a badge without a look")
        XCTAssertEqual(Set(Theme.badges.values).count, Theme.badges.count, "two badges for one look")
        XCTAssertEqual(Set(Theme.badges.values).union(Theme.free).union([.stars]), Set(Theme.allCases), "a look nobody can have")
        for theme in Theme.offered { XCTAssertFalse(theme.name.isEmpty); XCTAssertEqual(theme.rule == nil, theme.way == .free) }
        XCTAssertEqual(Set(Theme.allCases.map(\.name)).count, Theme.allCases.count)
    }

    func testABadgeOpensItsLook() {
        let w = wardrobe(), o = out()
        w.take([award(.highGround, by: o.id), award(.tenK, 4)], [o], sun: day)
        XCTAssertTrue(w.has(.clouds)); XCTAssertFalse(w.has(.alpine)); XCTAssertEqual(w.count, 7)
        // The next time the app opens it is still there.
        XCTAssertTrue(wardrobe().has(.clouds))
    }
    /// The outing is deleted, and with it the badge: the look stays, worn or not.
    func testOnceEarnedItStays() async {
        let w = wardrobe(), o = out()
        w.take([award(.highGround, by: o.id)], [o], sun: day)
        w.wear(background: .clouds); await w.wear(icon: .clouds)
        w.take([award(.highGround, 0)], [], sun: day)
        XCTAssertTrue(w.has(.clouds)); XCTAssertEqual(wardrobe().background, .clouds); XCTAssertEqual(wardrobe().icon, .clouds)
    }

    func testTheIconAndTheGroundAreApart() async {
        let p = Pocket(), w = wardrobe(p)
        let took = await w.wear(icon: .midnight)
        XCTAssertTrue(took); XCTAssertEqual(p.name, "Icon-midnight"); XCTAssertEqual(w.icon, .midnight); XCTAssertEqual(w.background, .sky)
        w.wear(background: .rose)
        XCTAssertEqual(w.icon, .midnight); XCTAssertEqual(w.background, .rose)
        let again = wardrobe(p)
        XCTAssertEqual(again.icon, .midnight); XCTAssertEqual(again.background, .rose)
        // Back to the one the app comes with. Asked for twice, the phone is told once.
        await w.wear(icon: .sky); await w.wear(icon: .sky)
        XCTAssertNil(p.name); XCTAssertEqual(p.asked, 2)
    }
    func testWhatIsLockedIsNotWorn() async {
        let p = Pocket(), w = wardrobe(p)
        let took = await w.wear(icon: .gold)
        w.wear(background: .gold)
        XCTAssertFalse(took); XCTAssertEqual(p.asked, 0); XCTAssertEqual(w.icon, .sky); XCTAssertEqual(w.background, .sky)
    }
    func testAPhoneThatSaysNoKeepsTheOneBefore() async {
        let p = Pocket(), w = wardrobe(p)
        await w.wear(icon: .pearl); p.says = false
        let took = await w.wear(icon: .mint)
        XCTAssertFalse(took); XCTAssertEqual(w.icon, .pearl); XCTAssertEqual(p.name, "Icon-pearl"); XCTAssertEqual(wardrobe(p).icon, .pearl)
    }

    /// A look this copy does not know, or one that was never earned: the sky. The names of others are kept for the copy that has them.
    func testALookThatIsGone() async {
        store.set("lava", forKey: Wardrobe.Key.background); store.set("lava", forKey: Wardrobe.Key.icon); store.set(["lava", "snow"], forKey: Wardrobe.Key.earned)
        let p = Pocket(); p.name = "Icon-lava"
        let w = wardrobe(p), o = out()
        XCTAssertEqual(w.background, .sky); XCTAssertEqual(w.icon, .sky); XCTAssertTrue(w.has(.snow))
        await w.settle()
        XCTAssertNil(p.name, "an icon the app no longer has is taken off")
        w.take([award(.oneMile, by: o.id)], [o], sun: day)
        XCTAssertEqual(store.stringArray(forKey: Wardrobe.Key.earned), ["lava", "meadow", "snow"])
        store.set("gold", forKey: Wardrobe.Key.background)
        XCTAssertEqual(wardrobe().background, .sky, "never earned")
    }
    /// The phone has the last word: put on a new one, the app begins with its first icon.
    func testANewPhoneBeginsWithTheFirstIcon() async {
        store.set("rose", forKey: Wardrobe.Key.icon); store.set("rose", forKey: Wardrobe.Key.background)
        let w = wardrobe()
        await w.settle()
        XCTAssertEqual(w.icon, .sky); XCTAssertEqual(w.background, .rose); XCTAssertEqual(store.string(forKey: Wardrobe.Key.icon), "sky")
        let p = Pocket(); p.name = "Icon-mint"
        let other = wardrobe(p)
        await other.settle()
        XCTAssertEqual(other.icon, .mint); XCTAssertEqual(p.asked, 0, "nothing to change, and no window that says so")
        // What was earned could not be read: the icon stays on.
        p.name = "Icon-gold"
        let third = wardrobe(p)
        await third.settle()
        XCTAssertEqual(third.icon, .gold); XCTAssertEqual(p.asked, 0)
    }

    func testHowFarALookIs() {
        let w = wardrobe(), o = out()
        w.take([award(.oneMile, by: o.id)], [o], sun: day)
        let all = w.stands([award(.oneMile, by: o.id), award(.hundredMiles, 98.8), award(.sevenDays, 6), award(.tenK, 0)])
        XCTAssertEqual(all.count, Theme.offered.count)
        XCTAssertEqual(all.filter(\.open).map(\.theme), Theme.free + [.meadow])
        let locked = all.filter { !$0.open }
        XCTAssertEqual(locked.prefix(2).map(\.theme), [.aurora, .gold], "the nearest first")
        XCTAssertEqual(locked[0].part, 0.988, accuracy: 0.0001); XCTAssertNotNil(locked[0].far); XCTAssertNil(locked.first { $0.theme == .alpine }?.far)
        XCTAssertEqual(locked.dropFirst(2).map(\.theme), Theme.toEarn.filter { ![.aurora, .gold, .meadow].contains($0) }, "the others as they always stand")
    }

    /// The sun six degrees down for some part of the way. Dusk is not dark, and without a place nobody knows.
    func testAfterDark() {
        let w = wardrobe(), o = out()
        XCTAssertNil(Wardrobe.afterDark([o], sun: day)); XCTAssertEqual(Wardrobe.afterDark([o], sun: night)?.id, o.id)
        XCTAssertNil(Wardrobe.afterDark([o]) { _, _ in -5.9 })
        XCTAssertNil(Wardrobe.afterDark([out(at: nil)], sun: night)); XCTAssertNil(Wardrobe.afterDark([out(minutes: 0.5)], sun: night), "a slip of the finger")
        // Dark only when it ends.
        let end = o.end
        XCTAssertEqual(Wardrobe.afterDark([o]) { d, _ in d >= end ? -7 : 2 }?.id, o.id)
        w.take([], [o], sun: day); XCTAssertFalse(w.has(.stars))
        w.take([], [o], sun: night); XCTAssertTrue(w.has(.stars))
        // The real sun: midnight in San Francisco is dark, noon is not.
        let real = out(0), late = out(12)
        XCTAssertEqual([real, late].filter { Wardrobe.afterDark([$0]) != nil }.count, 1)
    }

    /// Told once, only of the outing just finished, and never of what older ones had earned.
    func testNews() {
        let w = wardrobe(), old = out(-48), new = out()
        let awards = [award(.firstTracks, by: old.id), award(.highGround, by: new.id), award(.oneMile, by: new.id), award(.tenK, 3)]
        w.take(awards, [old, new], sun: day)
        XCTAssertEqual(w.news(of: new.id, awards, [old, new], sun: day), [.meadow, .clouds], "in the order they are shown")
        XCTAssertEqual(w.news(of: new.id, awards, [new], sun: night), [.meadow, .clouds, .stars])
        w.tell([.meadow, .clouds])
        XCTAssertEqual(w.news(of: new.id, awards, [old, new], sun: day), [])
        XCTAssertEqual(w.news(of: old.id, awards, [old, new], sun: day), [.snow])
    }
}
