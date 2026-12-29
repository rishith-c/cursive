import XCTest
@testable import Cursive

/// Every language of the app: nothing missing, nothing that would show a "%" or a code, and the words follow the choice.
final class TongueTests: XCTestCase {
    private var before = "en"
    override func setUp() { before = Tongue.code }
    override func tearDown() { Tongue.use(before) }

    private struct Book { var words: [String: String], counts: [String: [String: Any]] }
    private func book(_ code: String) throws -> Book {
        let folder = try XCTUnwrap(Bundle.main.url(forResource: code, withExtension: "lproj"), "no folder for \(code)")
        func read(_ name: String) throws -> [String: Any] {
            try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: folder.appending(path: name)), format: nil) as? [String: Any], "\(code) \(name)")
        }
        return Book(words: try XCTUnwrap(read("Localizable.strings") as? [String: String]), counts: try XCTUnwrap(read("Localizable.stringsdict") as? [String: [String: Any]]))
    }
    /// The holes of a text in the order of its arguments: "%2$lld of %1$@" and "%@, %lld" have the same.
    private func holes(_ s: String) -> [String] {
        var plain = 0, found: [Int: String] = [:]
        // By scalars: Odia and Telugu join a sign to a hole, and Swift takes both for one character.
        for m in s.replacingOccurrences(of: "%%", with: "").matches(of: /%(?:(\d+)\$)?(@|lld|lf|llu|d)/.matchingSemantics(.unicodeScalar)) {
            plain += 1
            found[m.1.flatMap { Int($0) } ?? plain] = String(m.2)
        }
        return found.sorted { $0.key < $1.key }.map { "\($0.key)\($0.value)" }
    }

    func testEveryLanguageHasEveryText() throws {
        let english = try book("en"), keys = Set(english.words.keys).union(english.counts.keys)
        XCTAssertGreaterThan(keys.count, 1_000)
        for code in Tongue.all {
            let b = try book(code), missing = keys.subtracting(b.words.keys).subtracting(b.counts.keys)
            XCTAssertTrue(missing.isEmpty, "\(code) misses \(missing.count): \(missing.sorted().prefix(5))")
            for (key, text) in b.words where !key.hasSuffix("##typed") {
                XCTAssertFalse(text.trimmingCharacters(in: .whitespaces).isEmpty, "\(code): \(key) is empty")
                XCTAssertEqual(holes(text), holes(key), "\(code): \(key) → \(text)")
                XCTAssertNil(text.firstMatch(of: /\{\d+\}|⟵|##|¦/), "\(code): \(key) → \(text)")
            }
        }
    }
    /// Counted texts: every form a language needs is there, and iOS picks one for every number.
    @MainActor func testCountedTexts() throws {
        for code in Tongue.all {
            Tongue.use(code)
            for n in [0, 1, 2, 3, 5, 11, 21, 100] {
                let s = tr("\(n) new badges")
                XCTAssertFalse(s.contains("%") || s.isEmpty, "\(code) \(n): \(s)")
                if n > 2 { XCTAssertTrue(s.contains("\(n)"), "\(code) \(n): \(s)") }
            }
        }
        Tongue.use("en")
        XCTAssertEqual(tr("\(1) new badges"), "1 new badge")
        XCTAssertEqual(tr("\(4) new badges"), "4 new badges")
    }
    /// A name goes into the sentence in every language, also where a sign is joined to the hole.
    @MainActor func testANameInASentence() {
        for code in Tongue.all {
            Tongue.use(code)
            for text in [tr("Block \("Maya")"), tr("Leave at \("6:15")")] {
                // As plain signs: Odia and Telugu join a sign of no width to the name, and Swift takes the two for one letter.
                XCTAssertTrue(["Maya", "6:15"].contains { (text as NSString).range(of: $0, options: .literal).location != NSNotFound }, "\(code): \(text)"); XCTAssertFalse(text.contains("%") || text.contains("@"), "\(code): \(text)")
            }
        }
    }
    /// The permission texts and Siri's sentences are iOS's to show: each language brings its own.
    func testWhatIOSAsks() throws {
        let asked = Bundle.main.infoDictionary?.keys.filter { $0.hasSuffix("UsageDescription") } ?? []
        XCTAssertGreaterThan(asked.count, 5)
        for code in Tongue.all where !code.hasPrefix("en") {
            let folder = try XCTUnwrap(Bundle.main.url(forResource: code, withExtension: "lproj"))
            let info = try XCTUnwrap(NSDictionary(contentsOf: folder.appending(path: "InfoPlist.strings")) as? [String: String], code)
            for key in asked { XCTAssertFalse((info[key] ?? "").isEmpty, "\(code) has no words for \(key)") }
        }
    }
    @MainActor func testTheChoiceCounts() {
        Tongue.use("de")
        XCTAssertEqual(tr("Continue"), "Weiter")
        XCTAssertTrue(Tongue.latin); XCTAssertFalse(Tongue.rightToLeft)
        XCTAssertEqual(Tongue.name("de"), "Deutsch")
        Tongue.use("ar")
        XCTAssertNotEqual(tr("Continue"), "Continue")
        XCTAssertTrue(Tongue.rightToLeft); XCTAssertFalse(Tongue.latin)
        // One kind of digits everywhere.
        XCTAssertEqual(IntegerFormatStyle<Int>(locale: Tongue.locale).format(1234).filter(\.isNumber), "1234")
        Tongue.use("en")
        XCTAssertEqual(tr("Continue"), "Continue")
    }
    /// Two meanings of one English word are two keys; what stands behind the marks is never shown.
    @MainActor func testMarksAreNeverShown() {
        for code in ["en", "de", "ja"] { Tongue.use(code); XCTAssertFalse(tr("Type##with the keyboard").contains("#"), code) }
    }
    /// No voice for a language: what is said on a run is said in English, what is shown stays.
    @MainActor func testSpokenInEnglishWhereThereIsNoVoice() {
        let speaks = Tongue.speaks; defer { Tongue.speaks = speaks }
        Tongue.use("de"); Tongue.speaks = { $0 != "de" }
        XCTAssertEqual(Tongue.aloud { tr("Continue") }, "Continue")
        XCTAssertEqual(tr("Continue"), "Weiter")
    }

    // In CursiveTests/TongueTests.swift, class TongueTests. The same check ran on the Mac as a small program; the XCTest itself was not run.
    /// The card on the Lock Screen is another program, but its words are in the app's tables too.
    func testTheCardHasItsWords() throws {
        let ios = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: ios.appending(path: "CursiveWidgets/OutingCard.swift"), encoding: .utf8)
        let keys = Set(source.matches(of: /\btr\("([^"\\]+)"\)/).map { String($0.1) }), words = try book("de").words
        XCTAssertGreaterThan(keys.count, 5)
        XCTAssertEqual(keys.filter { words[$0] == nil }.sorted(), [], "only in English on the Lock Screen")
    }
}
