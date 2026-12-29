import Observation
import WatchConnectivity
import WatchKit

/// What the phone left here, so the watch can start without it, and the way back: outings recorded on the wrist go over as
/// files. Nothing of it leaves the two devices.
@MainActor @Observable final class ShelfStore: NSObject {
    private(set) var shelf = Shelf()
    /// The language the phone speaks: the watch follows it.
    private(set) var tongue = Tongue.code
    /// The phone has said something outside the workout session, and about which outing.
    @ObservationIgnored var heard: (Talk, UUID?) -> Void = { _, _ in }
    @ObservationIgnored private let phone = WCSession.default

    override init() {
        super.init()
        Disk.open()
        if let s = (try? Data(contentsOf: Disk.shelf)).flatMap(Shelf.init) { shelf = s }
        phone.delegate = self
        phone.activate()
    }

    /// The phone is near enough to answer.
    var near: Bool { phone.activationState == .activated && phone.isReachable }

    /// For what must arrive although the workout session both share is gone or silent: it goes over by itself, now or later.
    func say(_ talk: Talk, about outing: UUID) {
        guard phone.activationState == .activated else { return }
        phone.transferUserInfo([Talk.key: talk.data, Talk.outing: outing.uuidString])
    }

    /// Hands over every finished outing the phone does not have yet. The system goes on with it while Cursive is closed.
    func hand() {
        guard phone.activationState == .activated else { return }   // comes back here once it is
        let under = Set(phone.outstandingFileTransfers.map(\.file.fileURL.lastPathComponent))
        for file in Disk.finished where !under.contains(file.lastPathComponent) { phone.transferFile(file, metadata: nil) }
    }

    private func take(_ data: Data?) {
        guard let data, let s = Shelf(data), s != shelf else { return }
        shelf = s
        try? data.write(to: Disk.shelf, options: Disk.how)
    }
    private func speak(_ code: String?) {
        guard let code, code != Tongue.code, Tongue.all.contains(code) else { return }
        Tongue.choose(code)
        tongue = code
    }
    private func hear(_ data: Data?, about outing: UUID? = nil) {
        guard let talk = data.flatMap(Talk.init) else { return }
        if case .kept(let id) = talk { Disk.forget(id) }
        heard(talk, outing)
    }

    /// The phone's data reaches the delegate a moment after the app was woken for it; only then may the app sleep again.
    func finish(_ task: WKRefreshBackgroundTask) {
        Task {
            for _ in 0..<20 where phone.activationState != .activated || phone.hasContentPending { try? await Task.sleep(for: .seconds(0.5)) }
            task.setTaskCompletedWithSnapshot(false)
        }
    }
}

/// WatchConnectivity calls from a thread of its own.
extension ShelfStore: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let data = session.receivedApplicationContext[Shelf.key] as? Data, code = session.receivedApplicationContext[Shelf.tongue] as? String
        inTurn { [weak self] in self?.speak(code); self?.take(data); self?.hand() }
    }
    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let data = context[Shelf.key] as? Data, code = context[Shelf.tongue] as? String
        inTurn { [weak self] in self?.speak(code); self?.take(data) }
    }
    nonisolated func session(_ session: WCSession, didReceiveUserInfo info: [String: Any] = [:]) {
        let data = info[Talk.key] as? Data, id = (info[Talk.outing] as? String).flatMap(UUID.init)
        // One without an id is about nobody knows which: only what names its own outing may count then.
        inTurn { [weak self] in self?.hear(data, about: id ?? UUID()) }
    }
    nonisolated func session(_ session: WCSession, didReceiveMessageData data: Data) { inTurn { [weak self] in self?.hear(data) } }
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) { inTurn { [weak self] in self?.hand() } }
    /// Delivered: the system keeps the file for the phone's app from here on.
    nonisolated func session(_ session: WCSession, didFinish transfer: WCSessionFileTransfer, error: Error?) {
        guard error == nil else { return }
        try? FileManager.default.removeItem(at: transfer.file.fileURL)
    }
}

extension Shelf {
    /// Beside the shelf in the application context: the code of the phone's language, `Tongue.code`.
    static let tongue = "tongue"
}

/// The watch's disk: the shelf, the outing under way, and the finished ones the phone does not have yet.
enum Disk {
    private static let folder = URL.applicationSupportDirectory.appending(path: "wrist"), done = folder.appending(path: "finished")
    /// Written in turn and beside the screen: hours of recording take a while to write.
    private static let queue = DispatchQueue(label: "app.cursive.disk", qos: .utility)
    /// Not only while the watch is unlocked: it locks as soon as it is off the wrist.
    static let how: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
    static let shelf = folder.appending(path: "shelf")
    private static let live = folder.appending(path: "live")

    static func open() { try? FileManager.default.createDirectory(at: done, withIntermediateDirectories: true) }

    static var outing: WristOuting? { (try? Data(contentsOf: live)).flatMap { try? JSONDecoder().decode(WristOuting.self, from: $0) } }
    static func write(_ o: WristOuting) { queue.async { try? JSONEncoder().encode(o).write(to: live, options: how) } }

    static var finished: [URL] { (try? FileManager.default.contentsOfDirectory(at: done, includingPropertiesForKeys: nil)) ?? [] }
    /// From the outing under way to one that waits for the phone. In this order, so that at no moment it is nowhere.
    static func put(_ f: FromWrist) {
        queue.sync {
            do { try f.data.write(to: done.appending(path: f.run.id.uuidString), options: how) } catch { return }
            try? FileManager.default.removeItem(at: live)
        }
    }
    static func forget(_ id: UUID) { try? FileManager.default.removeItem(at: done.appending(path: id.uuidString)) }
}
