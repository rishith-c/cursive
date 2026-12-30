import CoreImage
import PassKit
import UIKit
import Vision
import XCTest
@testable import Cursive

/// The link to a person, and the QR code that holds it.
final class FriendCodeTests: XCTestCase {
    private func link(_ s: String) -> String? { FriendLink.handle(in: s) }

    func testTheLinkThereAndBack() throws {
        for name in ["sam", "mayalin", "a.b_c", "x_1", "very.long.name_12345", "end."] {
            let url = try XCTUnwrap(FriendLink.url(name)); XCTAssertEqual(FriendLink.handle(in: url), name); XCTAssertEqual(url.scheme, "https"); XCTAssertFalse(url.absoluteString.hasSuffix("."))
        }
        XCTAssertEqual(FriendLink.url("mayalin")?.absoluteString, "https://gocursive.vercel.app/add/mayalin")
        XCTAssertEqual(link("cursive://add/mayalin"), "mayalin"); XCTAssertEqual(link(" https://gocursive.vercel.app/add/MayaLin/\n"), "mayalin")
        for bad in ["", "ab", "maya lin", "maya/lin", "máya", "a_name_that_is_far_too_long"] { XCTAssertNil(FriendLink.url(bad), bad) }
    }
    /// A code on a wall can hold any address: only ours is read.
    func testNoOtherLink() {
        for bad in ["https://gocursive.vercel.app.evil.example/add/mayalin", "https://evil.example/add/mayalin", "http://gocursive.vercel.app/add/mayalin", "https://gocursive.vercel.app@evil.example/add/mayalin", "https://maya@gocursive.vercel.app/add/mayalin",
                    "https://gocursive.vercel.app:8080/add/mayalin", "https://gocursive.vercel.app/add/maya%2Flin", "https://gocursive.vercel.app/add/", "https://gocursive.vercel.app/add/mayalin/more", "https://gocursive.vercel.app//add/mayalin", "https://gocursive.vercel.app/support.html",
                    "cursive://join/abcdefghijkl", "cursive://add", "cursive://add/", "cursive://add/a/b", "cursive:add/mayalin", "javascript://gocursive.vercel.app/add/mayalin", "mayalin", "WIFI:S:home;T:WPA;P:secret;;", "tel:5550100"] { XCTAssertNil(link(bad), bad) }
    }
    /// An invitation to a plan and the link to a person are never taken for each other.
    func testBesideAnInvitation() throws {
        XCTAssertNil(FriendLink.handle(in: try XCTUnwrap(URL(string: "cursive://join/abcdefghijkl"))))
        XCTAssertNotEqual(try XCTUnwrap(URL(string: "cursive://add/abcdefghijkl")).host(), "join")
    }

    private func read(_ image: CGImage) throws -> [String] {
        let r = VNDetectBarcodesRequest(); r.symbologies = [.qr]
        // The simulator has no neural engine.
        #if targetEnvironment(simulator)
        r.revision = VNDetectBarcodesRequestRevision1
        #endif
        try VNImageRequestHandler(cgImage: image).perform([r])
        return (r.results ?? []).compactMap(\.payloadStringValue)
    }
    /// With the C in its middle and its corners round, a camera still reads it: small, large, soft and pale.
    func testTheCodeIsRead() throws {
        for name in ["sam", "mayalin", "very.long.name_12345"] {
            let text = try XCTUnwrap(FriendLink.url(name)).absoluteString, code = try XCTUnwrap(FriendCode(text))
            for side in [120, 200, 420, 1_024] { XCTAssertEqual(try read(try XCTUnwrap(code.picture(side: side))), [text], "\(name) at \(side)") }
            let sharp = CIImage(cgImage: try XCTUnwrap(code.picture(side: 300)))
            let soft = sharp.clampedToExtent().applyingGaussianBlur(sigma: 1.5).cropped(to: sharp.extent).applyingFilter("CIColorControls", parameters: ["inputContrast": 0.6])
            XCTAssertEqual(try read(try XCTUnwrap(CIContext().createCGImage(soft, from: sharp.extent))), [text], "\(name), out of focus in the sun")
        }
    }
    /// The highest correction gives back three squares in ten; the C and its room take less than a third of that.
    func testTheLetterCoversLittle() throws {
        for name in ["sam", "mayalin", "very.long.name_12345"] {
            let code = try XCTUnwrap(FriendCode(try XCTUnwrap(FriendLink.url(name)).absoluteString))
            XCTAssertTrue([33, 37, 41].contains(code.count), "\(code.count)"); XCTAssertEqual(code.hole % 2, 1)
            XCTAssertLessThan(Double.pi / 4 * pow(Double(code.hole), 2) / pow(Double(code.count), 2), 0.1)
            // Its three eyes are whole.
            for (x, y) in [(0, 0), (code.count - 7, 0), (0, code.count - 7)] { for i in 0..<7 { XCTAssertTrue(code.rows[y][x + i] && code.rows[y + 6][x + i] && code.rows[y + i][x] && code.rows[y + 3][x + 3]) } }
            let box = CGRect(x: 0, y: 0, width: 410, height: 410), mark = code.letter(in: box), s = 410 / CGFloat(code.count)
            let round = CGPath(ellipseIn: CGRect(x: 205, y: 205, width: 0, height: 0).insetBy(dx: -CGFloat(code.hole) / 2 * s, dy: -CGFloat(code.hole) / 2 * s), transform: nil)
            XCTAssertTrue(round.boundingBox.contains(mark.line.boundingBox.insetBy(dx: -mark.width / 2, dy: -mark.width / 2)))
        }
    }

    /// The picture that Save keeps, and one of it on a small screen.
    @MainActor func testThePictureToKeepIsRead() throws {
        let me = Profile(id: UUID(), handle: "sam", name: "Sam Ortiz"), data = try XCTUnwrap(CodePicture(me)?.image), image = try XCTUnwrap(UIImage(data: data)?.cgImage)
        XCTAssertEqual([image.width, image.height], [1_080, 1_440]); XCTAssertEqual(try read(image), ["https://gocursive.vercel.app/add/sam"])
        let small = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 180, height: 240), format: { $0.scale = 1; return $0 }(UIGraphicsImageRendererFormat())).image { _ in UIImage(cgImage: image).draw(in: CGRect(x: 0, y: 0, width: 180, height: 240)) }.cgImage)
        XCTAssertEqual(try read(small), ["https://gocursive.vercel.app/add/sam"])
        XCTAssertNil(CodePicture(Profile(id: UUID(), handle: "", name: "")))
    }

    // MARK: The screen's light

    @MainActor func testTheScreenIsPutBack() {
        var now: CGFloat = 0.4, set: [CGFloat] = []
        let light = ScreenLight(read: { now }, write: { now = $0; set.append($0) })
        light.back(); XCTAssertEqual(set, [], "nothing was changed")
        light.up(); light.up(); XCTAssertEqual(now, 1)
        light.back(); XCTAssertEqual(now, 0.4); light.back(); XCTAssertEqual(set, [1, 0.4])
        // Turned down by hand meanwhile: that stays.
        light.up(); now = 0.2; light.back(); XCTAssertEqual(now, 0.2)
        light.up(); light.back(); XCTAssertEqual(now, 0.2)
    }

    // MARK: Whose link it is

    func testWhatSomebodyIsToYou() {
        let me = UUID(), her = Profile(id: UUID(), handle: "lenaruiz", name: "Lena Ruiz")
        func bond(_ all: [(UUID, UUID, String)], asked: Bool = false) -> AddFriendPage.Bond { .of(her, me: me, among: all.map { .init(id: UUID(), requester: $0.0, addressee: $0.1, status: $0.2, from: nil, to: nil) }, asked: asked) }
        XCTAssertEqual(bond([]), .stranger); XCTAssertEqual(bond([(me, UUID(), "accepted"), (UUID(), me, "pending")]), .stranger, "others are not her")
        XCTAssertEqual(bond([(her.id, me, "pending")]), .asksYou); XCTAssertEqual(bond([(me, her.id, "pending")]), .asked, "asked last week")
        XCTAssertEqual(bond([], asked: true), .asked); XCTAssertEqual(bond([(her.id, me, "accepted")], asked: true), .friends)
        // Both asked at the same moment, and one was answered.
        XCTAssertEqual(bond([(me, her.id, "pending"), (her.id, me, "accepted")]), .friends)
        XCTAssertEqual(AddFriendPage.Bond.of(her, me: her.id, among: [], asked: false), .you)
    }

    // MARK: Apple Wallet

    func testOnlyAWholeSignedCard() {
        XCTAssertNil(WalletPass.read(Data())); XCTAssertNil(WalletPass.read(Data(#"{"message":"not set up"}"#.utf8))); XCTAssertNil(WalletPass.read(Data([0x50, 0x4B, 3, 4, 0, 0, 0, 0])))
    }
    /// Not set up on the server: nothing is shown, and the server is not asked again for the same name.
    @MainActor func testAskedOnce() async {
        final class Count: @unchecked Sendable { var n = 0 }
        let count = Count(), api = SocialAPI(vault: UUID().uuidString) { _ in throw URLError(.notConnectedToInternet) }
        let wallet = WalletPass(can: true) { _ in count.n += 1; throw SocialError.server }
        await wallet.look(for: nil, api); XCTAssertEqual(count.n, 0, "nobody is signed in")
        var me = Profile(id: UUID(), handle: "sam", name: "Sam Ortiz")
        for _ in 0..<3 { await wallet.look(for: me, api) }
        XCTAssertEqual(count.n, 1); XCTAssertNil(wallet.pass)
        me.handle = "samo"; await wallet.look(for: me, api); XCTAssertEqual(count.n, 2, "a new username is a new card")
        let never = WalletPass(can: false) { _ in count.n += 1; return Data() }
        await never.look(for: me, api); XCTAssertEqual(count.n, 2)
    }
    /// What the app remembers of a card that was added is a mark, never whose it is.
    @MainActor func testAnAddedCardIsRememberedWithoutTheName() async {
        let name = "wallet " + UUID().uuidString, kept = UserDefaults(suiteName: name)!; defer { kept.removePersistentDomain(forName: name) }
        let api = SocialAPI(vault: UUID().uuidString) { _ in throw URLError(.notConnectedToInternet) }, me = Profile(id: UUID(), handle: "sam", name: "Sam Ortiz")
        let wallet = WalletPass(can: true, kept: kept) { _ in throw SocialError.server }
        await wallet.look(for: me, api)
        wallet.done(false); XCTAssertNil(kept.string(forKey: "walletCard"), "put away, not added")
        wallet.done(true); let mark = kept.string(forKey: "walletCard") ?? ""
        XCTAssertFalse(mark.isEmpty)
        for word in ["sam", "ortiz", me.id.uuidString.lowercased()] { XCTAssertFalse(mark.lowercased().contains(word)) }
    }
}
