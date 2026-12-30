import SwiftUI

/// The picture of somebody without an account: a file on this phone that no server knows of. With an account the picture is
/// the profile's (`Social.setFace`), and this one waits until they say it may go there: nothing is sent by itself.
@MainActor @Observable final class OwnFace {
    static let shared = OwnFace()
    private(set) var image: UIImage?
    @ObservationIgnored private let file: URL

    init(file: URL = URL.applicationSupportDirectory.appending(path: "own face.jpg")) {
        self.file = file
        image = (try? Data(contentsOf: file)).flatMap(Social.face)
    }
    /// Drawn again small and square, as for the server, so where and when it was taken is not in the file.
    func keep(_ new: UIImage) throws {
        let jpeg = Social.square(new)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try jpeg.write(to: file, options: [.atomic, .completeFileProtection])
        image = UIImage(data: jpeg)
    }
    func forget() { try? FileManager.default.removeItem(at: file); image = nil }
}
