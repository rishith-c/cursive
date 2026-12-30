import AVFoundation
import PassKit
import Photos
import SwiftUI
import VisionKit

/// Your QR code: whoever points a camera at it comes to your page in Cursive, or to our website where the app is missing. For
/// people whose username is hard to say. It can be sent, saved, put into Apple Wallet, and turned round: Scan reads a friend's.
struct CodePage: View {
    @Environment(Social.self) private var social
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @State private var light = ScreenLight()
    @State private var scanning = false
    @State private var naming = false
    /// Read by Scan: their page comes up once the camera is gone.
    @State private var found: String?
    @State private var person: Person?
    @State private var saved = false
    @State private var refused = false
    private let wallet = WalletPass.shared
    private struct Person: Identifiable { var id: String }

    var body: some View {
        ScenePage(tall: 874) { SkyGround() } signs: { signs } content: {
            VStack(alignment: .leading, spacing: 0) {
                PageTitle(tr("Your QR code")).accessibilityAddTraits(.isHeader)
                if let me = social.me, let url = FriendLink.url(me.handle), let code = FriendCode(url.absoluteString) {
                    CodeCard(code: code, name: me.name, handle: me.handle).padding(.top, Spacing.x24)
                    Whole(tr("Friends point their camera at it to add you.")).kitType(.text).foregroundStyle(Kit.soft).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, Spacing.x16)
                    card.padding(.top, Spacing.x16)
                } else {
                    Whole(tr("Sign in to share plans and chat. Your friends stay with you on any phone.")).kitType(.text).padding(.top, Spacing.x8)
                }
            }
            .foregroundStyle(Kit.ink).padding(.horizontal, Kit.margin).padding(.top, Spacing.x12).padding(.bottom, Spacing.x24)
        }
        .actionBar {
            if social.me != nil { KitButton(text: tr("Scan"), icon: "qrcode.viewfinder", style: .clear) { scanning = true } }
        } main: {
            if let me = social.me, let url = FriendLink.url(me.handle) {
                ShareLink(item: url) { HStack(spacing: Spacing.x8) { Image(systemName: "square.and.arrow.up").font(Kit.inter(16, 400)).accessibilityHidden(true); Text(tr("Share")).lineLimit(1) }.modifier(PillLook()) }.buttonStyle(.plain).accessibilityIdentifier("shareCode")
            } else { KitButton(text: tr("Sign in")) { naming = true } }
        }
        .onAppear { shine() }.onDisappear { light.back() }
        .onChange(of: phase) { shine() }.onChange(of: scanning) { shine() }.onChange(of: social.me?.id) { shine() }
        .task(id: social.me?.handle) { await wallet.look(for: social.me, social.api) }
        .fullScreenCover(isPresented: $scanning, onDismiss: { if let found { person = Person(id: found) }; found = nil }) { ScanPage { found = $0 } }
        .sheet(item: $person) { AddFriendPage(name: $0.id).presentationDragIndicator(.visible) }
        .kitSheet(isPresented: $naming) { Introduction() }
        .alert(tr("Cursive may not add to your photos."), isPresented: $refused) {
            Button(tr("Open Settings")) { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }
            Button(tr("Not now"), role: .cancel) {}
        }
    }
    /// Bright while the code is what is on the screen, and at no other time.
    private func shine() { if phase == .active, !scanning, social.me != nil { light.up() } else { light.back() } }

    @ViewBuilder private var signs: some View {
        BackSign(); Spacer(minLength: 0)
        if let me = social.me { RoundSign(saved ? "checkmark" : "square.and.arrow.down", saved ? tr("Saved") : tr("Save")) { save(me) }.disabled(saved) }
    }
    /// Apple's own button, once our server has made the card.
    @ViewBuilder private var card: some View {
        if let pass = wallet.pass { AddPassToWalletButton([pass]) { wallet.done($0) }.addPassToWalletButtonStyle(.black).frame(height: 50) }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-wallet") { AddPassToWalletButton {}.addPassToWalletButtonStyle(.black).frame(height: 50) }
        #endif
    }
    private func save(_ me: Profile) {
        guard let picture = CodePicture(me)?.image else { return }
        Task {
            guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else { refused = true; return }
            guard (try? await Self.keep(picture)) != nil else { return }
            Haptics.play(.tick); saved = true
            try? await Task.sleep(for: .seconds(3)); saved = false
        }
    }
    /// Photos works on a queue of its own.
    private nonisolated static func keep(_ picture: Data) async throws {
        try await PHPhotoLibrary.shared().performChanges { PHAssetCreationRequest.forAsset().addResource(with: .photo, data: picture, options: nil) }
    }
}

/// The code with whose it is under it, on white, with the empty edge that a camera needs.
struct CodeCard: View {
    var code: FriendCode, name: String, handle: String
    var body: some View {
        VStack(spacing: 0) {
            CodeMark(code: code).aspectRatio(1, contentMode: .fit).frame(maxWidth: 306).accessibilityElement().accessibilityLabel(tr("Your QR code")).accessibilityAddTraits(.isImage)
            Whole(name).kitType(.heading).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x24)
            Text(verbatim: "@\(handle)").kitType(.text).foregroundStyle(Kit.muted).lineLimit(1).minimumScaleFactor(0.6)
        }
        .foregroundStyle(Kit.ink).padding(.horizontal, Spacing.x32).padding(.top, Spacing.x32).padding(.bottom, Spacing.x24)
        .frame(maxWidth: .infinity).background(Kit.paper, in: .rect(cornerRadius: Kit.radius, style: .continuous))
    }
}

/// The code itself, sharp at every size, and never the other way round: a mirrored one cannot be read.
struct CodeMark: View {
    var code: FriendCode
    private struct Squares: Shape {
        var code: FriendCode
        var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
        func path(in r: CGRect) -> Path { Path(code.path(in: r)) }
    }
    private struct Letter: Shape {
        var code: FriendCode
        var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
        func path(in r: CGRect) -> Path { let l = code.letter(in: r); return Path(l.line.copy(strokingWithWidth: l.width, lineCap: .round, lineJoin: .round, miterLimit: 4)) }
    }
    var body: some View { ZStack { Squares(code: code); Letter(code: code) }.foregroundStyle(Kit.accent) }
}

/// The card as a picture for Photos or a poster, 1080 by 1440. Its type is part of the picture and does not follow the
/// phone's text size.
struct CodePicture {
    var code: FriendCode, name: String, handle: String
    init?(_ me: Profile) { guard let url = FriendLink.url(me.handle), let code = FriendCode(url.absoluteString) else { return nil }; self.code = code; name = me.name; handle = me.handle }
    @MainActor var image: Data? { let r = ImageRenderer(content: Card(picture: self)); r.scale = 3; r.isOpaque = true; return r.uiImage?.pngData() }

    struct Card: View {
        var picture: CodePicture
        var body: some View {
            VStack(spacing: 0) {
                CodeMark(code: picture.code).frame(width: 264, height: 264).padding(.top, 48)
                line(picture.name, "Manrope", 26, 650).padding(.top, 24)
                line("@\(picture.handle)", "Inter", 17, 400).foregroundStyle(Kit.muted).padding(.top, 4)
                Spacer(minLength: 0)
                line("Cursive", "Manrope", 17, 700).padding(.bottom, 24)
            }
            .foregroundStyle(Kit.ink).frame(width: 360, height: 480).background(Kit.paper)
        }
        private func line(_ words: String, _ family: String, _ size: CGFloat, _ weight: CGFloat) -> some View {
            Text(verbatim: words).font(Font(Kit.uiFont(family, size, weight))).tracking(size * (family == "Inter" ? TextStyle.secondary : .heading).tracking).lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 24)
        }
    }
}

// MARK: The other way round

/// The camera, looking for a friend's code. It reads our own links and nothing else: any other code is said to be none of
/// ours, and what stands in it is neither shown nor opened.
struct ScanPage: View {
    var found: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var state = Camera.asking
    /// Another kind of code was held out a moment ago.
    @State private var foreign = 0
    @State private var done = false
    enum Camera { case asking, on, denied, none }

    var body: some View {
        ZStack {
            switch state {
            case .asking: Color.black
            case .on: lens; finder
            case .denied, .none: closed
            }
        }
        .ignoresSafeArea()
        .overlay(alignment: .topLeading) { RoundSign("xmark", tr("Close")) { dismiss() }.padding(.horizontal, Kit.margin).padding(.vertical, Spacing.x8) }
        .background(state == .on || state == .asking ? .black : Kit.paper)
        .task { state = await Self.camera() }
        .task(id: foreign) {
            guard foreign > 0 else { return }
            AccessibilityNotification.Announcement(tr("That is not a Cursive link or code.")).post()
            try? await Task.sleep(for: .seconds(3)); if !Task.isCancelled { foreign = 0 }
        }
    }
    @ViewBuilder private var lens: some View {
        #if DEBUG
        if FaceDump.reads { Acted(read: read) } else { CodeCamera(read: read) }
        #else
        CodeCamera(read: read)
        #endif
    }
    private static func camera() async -> Camera {
        #if DEBUG
        if FaceDump.without || FaceDump.denied { return FaceDump.denied ? .denied : .none }
        if FaceDump.reads { return .on }
        #endif
        guard AVCaptureDevice.default(for: .video) != nil else { return .none }
        return switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .on
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .video) ? .on : .denied
        default: .denied
        }
    }
    private func read(_ text: String) {
        guard !done else { return }
        guard let name = FriendLink.handle(in: text) else { if foreign == 0 { foreign = 1 }; return }
        done = true; Haptics.play(.tick); found(name); dismiss()
    }

    /// Where to hold it, darker around, and what to do.
    private var finder: some View {
        let hole = RoundedRectangle(cornerRadius: Kit.radius, style: .continuous)
        return Color.black.opacity(0.4)
            .overlay { hole.frame(width: 264, height: 264).blendMode(.destinationOut) }.compositingGroup()
            .overlay { hole.stroke(.white, lineWidth: 3).frame(width: 264, height: 264) }.accessibilityHidden(true)
            .overlay {
                Whole(foreign > 0 ? tr("That is not a Cursive link or code.") : tr("Point at a friend’s code")).kitType(.text, 600).foregroundStyle(Kit.ink).multilineTextAlignment(.center)
                    .padding(.horizontal, Spacing.x16).padding(.vertical, Spacing.x12).background(Kit.paper, in: .rect(cornerRadius: Kit.radiusSmall, style: .continuous)).padding(.horizontal, Kit.margin)
                    // Under the frame, which stands in the very middle.
                    .alignmentGuide(VerticalAlignment.center) { $0[.top] - 132 - Spacing.x24 }
            }
            .allowsHitTesting(false)
    }
    private var closed: some View {
        VStack(alignment: .leading, spacing: Spacing.x24) {
            PageTitle(tr("Cursive cannot use the camera.")).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if state == .denied { KitButton(text: tr("Open Settings")) { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } } }
        }
        .padding(.horizontal, Kit.margin).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center).background { VStack(spacing: 0) { SkyGround().frame(height: 480); Kit.paper } }
    }
}

#if DEBUG
/// A wall with somebody's code on it, for a simulator, which has no camera. Opened from the code page it is read after a
/// moment.
private struct Acted: View {
    var read: (String) -> Void
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: "#7C8B98"), Color(hex: "#3C4852")], startPoint: .topLeading, endPoint: .bottomTrailing)
            if let url = FriendLink.url("lenaruiz"), let code = FriendCode(url.absoluteString) {
                CodeMark(code: code).frame(width: 152, height: 152).padding(Spacing.x24).background(.white, in: .rect(cornerRadius: Kit.radiusSmall)).rotationEffect(.degrees(-3))
                    .task { if !FaceDump.stands { try? await Task.sleep(for: .seconds(1.5)); if !Task.isCancelled { read(url.absoluteString) } } }
            }
        }
    }
}
#endif

/// Apple's scanner, which finds a code anywhere in the picture; where a phone has none, the plain one.
private struct CodeCamera: UIViewControllerRepresentable {
    var read: (String) -> Void
    func makeCoordinator() -> Reader { Reader(read) }
    func makeUIViewController(context: Context) -> UIViewController {
        guard DataScannerViewController.isSupported, DataScannerViewController.isAvailable else { return PlainScanner(context.coordinator) }
        let s = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .balanced, recognizesMultipleItems: true, isHighFrameRateTrackingEnabled: false, isPinchToZoomEnabled: true, isGuidanceEnabled: false, isHighlightingEnabled: false)
        s.delegate = context.coordinator
        return s
    }
    func updateUIViewController(_ v: UIViewController, context: Context) {
        context.coordinator.read = read
        if let s = v as? DataScannerViewController, !s.isScanning { try? s.startScanning() }
    }
    static func dismantleUIViewController(_ v: UIViewController, coordinator: Reader) { (v as? DataScannerViewController)?.stopScanning() }

    @MainActor final class Reader: NSObject, DataScannerViewControllerDelegate {
        var read: (String) -> Void
        init(_ read: @escaping (String) -> Void) { self.read = read }
        func dataScanner(_ s: DataScannerViewController, didAdd new: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let code) in new { if let text = code.payloadStringValue { read(text) } }
        }
    }
}
private final class PlainScanner: UIViewController, @preconcurrency AVCaptureMetadataOutputObjectsDelegate {
    private let reader: CodeCamera.Reader, session = AVCaptureSession(), queue = DispatchQueue(label: "app.cursive.code")
    private var preview: AVCaptureVideoPreviewLayer?
    init(_ reader: CodeCamera.Reader) { self.reader = reader; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { nil }
    override func viewDidLoad() {
        super.viewDidLoad()
        let out = AVCaptureMetadataOutput()
        guard let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input), session.canAddOutput(out) else { return }
        session.addInput(input); session.addOutput(out)
        out.setMetadataObjectsDelegate(self, queue: .main)
        if out.availableMetadataObjectTypes.contains(.qr) { out.metadataObjectTypes = [.qr] }
        let l = AVCaptureVideoPreviewLayer(session: session); l.videoGravity = .resizeAspectFill; view.layer.addSublayer(l); preview = l
    }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); preview?.frame = view.bounds }
    override func viewWillAppear(_ a: Bool) { super.viewWillAppear(a); nonisolated(unsafe) let s = session; queue.async { s.startRunning() } }
    override func viewDidDisappear(_ a: Bool) { super.viewDidDisappear(a); nonisolated(unsafe) let s = session; queue.async { s.stopRunning() } }
    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput all: [AVMetadataObject], from connection: AVCaptureConnection) {
        for case let code as AVMetadataMachineReadableCodeObject in all { if let text = code.stringValue { reader.read(text) } }
    }
}
