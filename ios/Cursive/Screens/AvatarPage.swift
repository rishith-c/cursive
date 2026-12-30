import AVFoundation
import ImagePlayground
import PhotosUI
import SwiftUI

/// Your picture: a scan of your face, a photo, or your own letters (designer, "Avatar"). One page in three steps. What the
/// camera or a photo gave is only held in memory: going back or leaving forgets it, and the picture there was stays.
struct AvatarPage: View {
    /// What the picture stands on, of the look somebody wears.
    var ground = FaceGround.sky
    @Environment(Social.self) private var social
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var step = Step.choose
    @State private var photo: PhotosPickerItem?
    @State private var letters = false
    @State private var attempt = Try()

    enum Step: Equatable { case choose, scan, looks(FacePicture, scanned: Bool) }

    init(ground: FaceGround = .sky, step: Step = .choose) { self.ground = ground; _step = State(initialValue: step) }

    var body: some View {
        ZStack {
            switch step {
            case .choose: AvatarChoice(ground: ground, photo: $photo, letters: $letters, attempt: attempt, scan: { go(.scan) }, use: use)
            case .scan: ScanStep(photo: $photo, letters: $letters, back: { go(.choose) }) { go(.looks($0, scanned: true)) }
            case .looks(let p, let scanned): LookStep(picture: p, scanned: scanned, ground: ground, photo: $photo, attempt: attempt, back: { go(.choose) }, again: { go(.scan) }, use: use).id(ObjectIdentifier(p.image))
            }
        }
        .animation(still ? nil : .easeInOut(duration: 0.25), value: step)
        .onChange(of: photo) { _, new in if let new { open(new) } }
        .kitSheet(isPresented: $letters) { LetterSheet(ground: ground, attempt: attempt, use: use) }
        .toolbarVisibility(.hidden, for: .navigationBar)
    }

    private func go(_ to: Step) { attempt.problem = nil; step = to; UIAccessibility.post(notification: .screenChanged, argument: nil) }
    private func open(_ item: PhotosPickerItem) {
        attempt {
            defer { photo = nil }
            // Said on the first page: the scan has only its one line.
            if step == .scan { step = .choose }
            guard let data = try? await item.loadTransferable(type: Data.self), let p = await FaceCut.photo(data) else { throw SocialError(words: tr("That photo could not be opened.")) }
            step = .looks(p, scanned: false)
        }
    }
    /// The one picture that is kept, small and square: on the profile, or without an account on this phone.
    private func use(_ image: UIImage) {
        attempt {
            if social.signedIn { try await social.setFace(image); OwnFace.shared.forget() }
            else { do { try OwnFace.shared.keep(image) } catch { throw SocialError.server } }
            Haptics.play(.stitch); letters = false; dismiss()
        }
    }
}

/// You, round: the picture on the profile, or without an account the one kept on this phone, or a plain sign.
struct OwnAvatar: View {
    var size: CGFloat = 40
    @Environment(Social.self) private var social
    var body: some View {
        if let me = social.me { Avatar(me, size: size) } else if let own = OwnFace.shared.image { RoundPicture(image: own, size: size) } else {
            Circle().fill(Color(hex: "#F5F9FD")).stroke(Kit.ink.opacity(0.06)).frame(width: size, height: size)
                .overlay { Image(systemName: "person").font(.system(size: size * 0.36, weight: .regular)).foregroundStyle(Kit.soft) }.accessibilityHidden(true)
        }
    }
}
private struct RoundPicture: View {
    var image: UIImage, size: CGFloat
    var body: some View { Image(uiImage: image).resizable().scaledToFill().frame(width: size, height: size).clipShape(.circle).accessibilityHidden(true) }
}

// MARK: The three ways

private struct AvatarChoice: View {
    var ground: FaceGround
    @Binding var photo: PhotosPickerItem?
    @Binding var letters: Bool
    var attempt: Try
    var scan: () -> Void, use: (UIImage) -> Void
    @Environment(Social.self) private var social

    var body: some View {
        // Made before there was an account: it is on the profile as soon as they say so.
        let waiting = social.signedIn && social.me?.avatar_path == nil ? OwnFace.shared.image : nil
        ScenePage(tall: 750) { SkyGround() } signs: { BackSign(); Spacer(minLength: 0) } content: {
            VStack(spacing: 0) {
                PageTitle(tr("Your avatar")).accessibilityAddTraits(.isHeader).frame(maxWidth: .infinity, alignment: .leading)
                Tallied { t in
                    FaceRings(days: t.week.ring, size: 204, ground: .sky) { size in if let waiting { RoundPicture(image: waiting, size: size) } else { OwnAvatar(size: size) } }
                }
                .frame(height: 300)
                VStack(spacing: Spacing.x8) {
                    if let waiting { KitButton(text: tr("Use this avatar"), busy: attempt.busy) { use(waiting) } }
                    KitButton(text: tr("Scan your face"), icon: "person.fill.viewfinder", style: waiting == nil ? .main : .clear, enabled: !attempt.busy, action: scan)
                }
                .padding(.top, Spacing.x24)
                OtherWays(photo: $photo, letters: $letters) {
                    if OwnFace.shared.image != nil || social.me?.avatar_path != nil {
                        Button { attempt { if social.me?.avatar_path != nil { try await social.setFace(nil) } else { OwnFace.shared.forget() } } } label: { SignLine("trash", tr("Remove photo"), end: .none, tall: 64) }
                    }
                }
                .padding(.top, Spacing.x16).disabled(attempt.busy)
                if let problem = attempt.problem { Whole(problem).kitType(.secondary).multilineTextAlignment(.center).padding(.top, Spacing.x16) }
                Text(tr("Face scans stay on this iPhone.")).kitType(.secondary).foregroundStyle(Kit.muted).multilineTextAlignment(.center).padding(.top, Spacing.x24)
            }
            .foregroundStyle(Kit.ink).buttonStyle(Pressed()).padding(.horizontal, Kit.margin).padding(.top, Spacing.x12).padding(.bottom, Spacing.x24)
        }
    }
}

/// A photo or letters: beside the scan, and in its place where there is no camera.
private struct OtherWays<More: View>: View {
    @Binding var photo: PhotosPickerItem?
    @Binding var letters: Bool
    @ViewBuilder var more: More
    var body: some View {
        SignGroup {
            PhotosPicker(selection: $photo, matching: .images) { SignLine("photo", tr("Choose a photo"), tall: 64) }
            Button { letters = true } label: { SignLine("textformat", tr("Use your own letters"), tall: 64) }
            more
        }
    }
}

// MARK: The scan

private struct ScanStep: View {
    @Binding var photo: PhotosPickerItem?
    @Binding var letters: Bool
    var back: () -> Void, done: (FacePicture) -> Void
    @State private var scanner = FaceScanner()
    /// Photos are open over it: the camera is off meanwhile.
    @State private var picking = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        let shut = scanner.state == .denied || scanner.state == .none
        ScenePage(tall: 750) { SkyGround() } signs: { RoundSign("chevron.backward", tr("Back"), action: back); Spacer(minLength: 0) } content: {
            VStack(spacing: 0) {
                if shut { closed } else {
                    // As tall as the longest of its lines, so that the window stays where it is.
                    ZStack { ForEach(FaceScan.Hint.allCases, id: \.self) { h in line(h).opacity(h == scanner.scan.hint ? 1 : 0) } }
                        .accessibilityElement(children: .ignore).accessibilityLabel(scanner.scan.hint.words).accessibilityAddTraits(.isHeader)
                        .padding(.top, Spacing.x32)
                    ScanDial(filled: scanner.scan.filled) { window }.padding(.top, Spacing.x32)
                }
            }
            .frame(maxWidth: .infinity).foregroundStyle(Kit.ink).buttonStyle(Pressed()).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
        }
        .safeAreaInset(edge: .bottom, spacing: Spacing.x16) {
            if !shut {
                Button { picking = true } label: {
                    HStack(spacing: Spacing.x8) {
                        Image(systemName: "photo").font(.system(size: 19, weight: .regular)).accessibilityHidden(true)
                        Text(tr("Use a photo instead")).kitType(.text, 550).multilineTextAlignment(.leading)
                    }
                    .foregroundStyle(Kit.accent).padding(.horizontal, Spacing.x16).frame(minHeight: 44)
                }
                .buttonStyle(Pressed()).padding(.bottom, Spacing.x24)
            }
        }
        .photosPicker(isPresented: $picking, selection: $photo, matching: .images)
        .task(id: picking) { if !picking { await scanner.run(); if let p = scanner.picture { Haptics.play(.rise); done(p) } } }
        .onChange(of: scanner.scan.hint) { _, new in AccessibilityNotification.Announcement(new.words).post() }
        .onChange(of: scanner.scan.step) { Haptics.play(.tick) }
    }
    private func line(_ h: FaceScan.Hint) -> some View { PageTitle(h.words).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }

    @ViewBuilder private var window: some View {
        #if DEBUG
        if let turn = scanner.acted, let face = FaceDump.drawn { Image(decorative: face.image, scale: 1).resizable().offset(x: turn) } else { live }
        #else
        live
        #endif
    }
    @ViewBuilder private var live: some View {
        if scanner.state == .running { CameraWindow(camera: scanner.camera).accessibilityHidden(true) }
        else { Image(systemName: "camera").font(.system(size: 44, weight: .light)).foregroundStyle(.white).accessibilityHidden(true) }
    }

    /// No camera, or one that was told no: a plain sentence and the other two ways.
    private var closed: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageTitle(tr("Cursive cannot use the camera.")).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).padding(.top, Spacing.x12)
            if scanner.state == .denied {
                KitButton(text: tr("Open Settings")) { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.padding(.top, Spacing.x32)
            }
            OtherWays(photo: $photo, letters: $letters) {}.padding(.top, Spacing.x16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
extension FaceScan.Hint {
    var words: String {
        switch self {
        case .ahead: tr("Look straight ahead")
        case .left: tr("Turn slightly left")
        case .right: tr("Turn slightly right")
        case .still: tr("Hold still")
        case .centre: tr("Center your face")
        case .closer: tr("Move closer")
        case .back: tr("Move back a little")
        case .light: tr("Find more light")
        case .alone: tr("One face at a time")
        }
    }
}

/// The round window and its 96 marks, which turn blue from the top on (designer: 344 wide, the window 288).
private struct ScanDial<Window: View>: View {
    var filled: Int
    @ViewBuilder var window: Window
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        GeometryReader { g in
            let k = g.size.width / 344
            ZStack {
                Ticks(count: Double(FaceScan.ticks)).stroke(Color(hex: "#889EB3"), style: .init(lineWidth: 2 * k, lineCap: .round))
                Ticks(count: Double(filled)).stroke(Kit.accent, style: .init(lineWidth: 3 * k, lineCap: .round)).animation(still ? nil : .easeOut(duration: 0.2), value: filled)
                window.frame(width: 288 * k, height: 288 * k).background(Color(hex: "#354855")).clipShape(.circle).overlay { Circle().stroke(.white, lineWidth: 2) }
            }
        }
        .aspectRatio(1, contentMode: .fit).frame(maxWidth: 344)
    }
}
private struct Ticks: Shape {
    var count: Double
    var animatableData: Double { get { count } set { count = newValue } }
    func path(in r: CGRect) -> Path {
        let k = r.width / 344, c = CGPoint(x: r.midX, y: r.midY)
        return Path { p in
            for i in 0..<FaceScan.ticks where Double(i) + 0.5 < count {
                let a = Double(i) * 2 * .pi / Double(FaceScan.ticks) - .pi / 2, out = 168 * k, into = (i % 8 == 0 ? 150 : 155) * k
                p.move(to: CGPoint(x: c.x + cos(a) * into, y: c.y + sin(a) * into)); p.addLine(to: CGPoint(x: c.x + cos(a) * out, y: c.y + sin(a) * out))
            }
        }
    }
}

/// What the front camera sees, as in a mirror.
private struct CameraWindow: UIViewRepresentable {
    var camera: FaceCamera
    func makeUIView(context: Context) -> Glass { Glass(camera) }
    func updateUIView(_ v: Glass, context: Context) {}

    final class Glass: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        private let camera: FaceCamera
        private var turn: AVCaptureDevice.RotationCoordinator?, watch: NSKeyValueObservation?
        init(_ camera: FaceCamera) {
            self.camera = camera
            super.init(frame: .zero)
            guard let l = layer as? AVCaptureVideoPreviewLayer else { return }
            l.session = camera.session; l.videoGravity = .resizeAspectFill
            // Its connection is there once the camera runs.
            NotificationCenter.default.addObserver(self, selector: #selector(runs), name: AVCaptureSession.didStartRunningNotification, object: camera.session)
        }
        required init?(coder: NSCoder) { nil }

        @objc private nonisolated func runs() { Task { @MainActor in upright() } }
        /// Every iPhone builds its front camera in its own way round, so the angle is asked for and not written down here.
        private func upright() {
            guard turn == nil, let device = FaceCamera.device else { return }
            let t = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: layer); turn = t
            if #available(iOS 27.0, *) { set(t.videoRotationAngleRelative(toDeviceOrientation: .portrait)) } else {
                watch = t.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak self] t, _ in let a = t.videoRotationAngleForHorizonLevelPreview; Task { @MainActor in self?.set(a) } }
            }
        }
        private func set(_ angle: CGFloat) {
            if let c = (layer as? AVCaptureVideoPreviewLayer)?.connection, c.isVideoRotationAngleSupported(angle) { c.videoRotationAngle = angle }
            camera.turn(to: angle)
        }
    }
}

// MARK: The looks

/// What the picture can look like: cut out on the ground of the app's look, as it is, or drawn by Apple's own maker on this
/// phone. That one needs Apple Intelligence, and where there is none nothing is said of it.
private struct LookStep: View {
    var picture: FacePicture, scanned: Bool, ground: FaceGround
    @Binding var photo: PhotosPickerItem?
    var attempt: Try
    var back: () -> Void, again: () -> Void, use: (UIImage) -> Void
    @Environment(\.supportsImagePlayground) private var able
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var made: [Look: UIImage] = [:]
    @State private var chosen: Look?
    /// The one that Apple's sheet is open for.
    @State private var drawing: Look?
    @State private var crop: FaceCrop
    /// Nobody could be cut out of it.
    @State private var whole = false

    init(picture: FacePicture, scanned: Bool, ground: FaceGround, photo: Binding<PhotosPickerItem?>, attempt: Try, back: @escaping () -> Void, again: @escaping () -> Void, use: @escaping (UIImage) -> Void) {
        self.picture = picture; self.scanned = scanned; self.ground = ground; _photo = photo; self.attempt = attempt; self.back = back; self.again = again; self.use = use
        _crop = State(initialValue: FaceCrop(picture)); _chosen = State(initialValue: scanned ? .portrait : .photo)
    }

    enum Look: CaseIterable { case portrait, photo, sketch, illustration, animation
        var words: String { switch self { case .portrait: tr("Portrait"); case .photo: tr("Photo"); case .sketch: tr("Sketch"); case .illustration: tr("Illustration"); case .animation: tr("Animation") } }
        /// Apple's name for it. nil: ours.
        var style: ImagePlaygroundStyle? { switch self { case .sketch: .sketch; case .illustration: .illustration; case .animation: .animation; default: nil } }
        /// Before it is drawn: its colour and a sign.
        var blank: (String, String) { switch self { case .sketch: ("#E4EBF2", "scribble"); case .illustration: ("#F5EBDD", "paintbrush.pointed"); case .animation: ("#DBEDFF", "cube"); default: ("#F5F9FD", "person") } }
    }
    private var draws: Bool {
        #if DEBUG
        if FaceDump.playground { return true }
        #endif
        return able
    }
    /// Four at most, so that each is large enough to choose by.
    private var looks: [Look] {
        let own: [Look] = whole ? [.photo] : scanned ? [.portrait, .photo] : [.photo, .portrait]
        return draws ? [own[0], .sketch, .illustration, .animation] : own
    }

    var body: some View {
        ScenePage(tall: 750) { SkyGround() } signs: { RoundSign("chevron.backward", tr("Back"), action: back); Spacer(minLength: 0) } content: {
            VStack(spacing: 0) {
                PageTitle(tr("Choose a look")).accessibilityAddTraits(.isHeader).frame(maxWidth: .infinity, alignment: .leading)
                hero.padding(.top, Spacing.x48)
                Text(tr("Drag and pinch to fit")).kitType(.secondary).foregroundStyle(Kit.muted).multilineTextAlignment(.center).padding(.top, Spacing.x12).opacity(chosen == .photo ? 1 : 0).accessibilityHidden(true)
                if looks.count > 1 {
                    HStack(alignment: .top, spacing: Spacing.x8) { ForEach(looks, id: \.self) { one($0) } }.padding(.top, Spacing.x24)
                }
                if let problem = attempt.problem { Whole(problem).kitType(.secondary).multilineTextAlignment(.center).padding(.top, Spacing.x24) }
            }
            .foregroundStyle(Kit.ink).padding(.horizontal, Kit.margin).padding(.top, Spacing.x12).padding(.bottom, Spacing.x24)
        }
        .floatingBar {
            VStack(spacing: Spacing.x8) {
                KitButton(text: tr("Use this avatar"), busy: attempt.busy, enabled: result) { if let image { use(image) } }
                Group {
                    if scanned { Button(action: again) { Other(words: tr("Scan again")) } } else { PhotosPicker(selection: $photo, matching: .images) { Other(words: tr("Choose a photo")) } }
                }
                .buttonStyle(Pressed()).disabled(attempt.busy)
            }
            .padding(.horizontal, Kit.margin).padding(.top, Spacing.x16).padding(.bottom, Spacing.x12).dynamicTypeSize(...DynamicTypeSize.accessibility2)
        }
        .task {
            guard made.isEmpty else { return }
            made[.photo] = FaceCut.plain(picture)
            if let cut = await FaceCut.portrait(picture, on: ground) { made[.portrait] = cut } else { whole = true; if chosen == .portrait { chosen = .photo } }
        }
        .modifier(AppleDraws(look: $drawing, source: made[.photo]) { look, image in made[look] = image; chosen = look; Haptics.play(.tick) })
    }
    /// What can be done in place of the large button.
    private struct Other: View {
        var words: String
        var body: some View { Text(words).kitType(.secondary, 650).foregroundStyle(Kit.accent).padding(.horizontal, Spacing.x16).frame(minHeight: 44).contentShape(.rect) }
    }

    /// What will be kept, as large as it is looked at.
    @ViewBuilder private var hero: some View {
        ZStack {
            if chosen == .photo { Cropped(picture: picture, crop: $crop, size: 244) }
            else if let chosen, let image = made[chosen] ?? made[.photo] { RoundPicture(image: image, size: 244).id(chosen) }
        }
        .frame(width: 244, height: 244).background(Color(hex: "#F5F9FD"), in: .circle).animation(still ? nil : .easeInOut(duration: 0.25), value: chosen).animation(still ? nil : .easeInOut(duration: 0.25), value: made.count)
    }
    private var result: Bool { chosen.map { $0 == .photo || made[$0] != nil } ?? false }
    private var image: UIImage? { chosen == .photo ? FaceCut.plain(picture, square: crop.square) : chosen.flatMap { made[$0] } }

    private func one(_ look: Look) -> some View {
        let on = chosen == look
        return Button {
            // A drawn one is made when it is asked for, and again when it is asked for again.
            if look.style != nil, on || made[look] == nil { drawing = look } else if !on { chosen = look; Haptics.play(.tick) }
        } label: {
            VStack(spacing: Spacing.x12) {
                Group {
                    if let image = made[look] { RoundPicture(image: image, size: 76) }
                    else { Circle().fill(Color(hex: look.blank.0)).overlay { Image(systemName: look.blank.1).font(.system(size: 24, weight: .regular)).foregroundStyle(Kit.soft) }.frame(width: 76, height: 76) }
                }
                .overlay { if on { Circle().strokeBorder(Kit.accent, lineWidth: 2).frame(width: 88, height: 88) } }
                Text(look.words).kitType(.secondary, on ? 650 : 500).foregroundStyle(on ? Kit.accent : Kit.ink).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity).contentShape(.rect)
        }
        .buttonStyle(Pressed()).disabled(attempt.busy).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .ignore).accessibilityLabel(look.words).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// A photo that can be moved and made larger in its round. Its own way round in every language.
private struct Cropped: View {
    var picture: FacePicture
    @Binding var crop: FaceCrop
    var size: CGFloat
    @State private var moved = CGSize.zero
    @State private var larger = 1.0
    var body: some View {
        Canvas { c, s in
            let k = s.width / crop.square.width
            c.draw(Image(decorative: picture.image, scale: 1), in: CGRect(x: -crop.square.minX * k, y: -crop.square.minY * k, width: crop.size.width * k, height: crop.size.height * k))
        }
        .frame(width: size, height: size).clipShape(.circle).contentShape(.circle)
        .highPriorityGesture(DragGesture(minimumDistance: 2).onChanged { v in
            crop.move(by: CGSize(width: v.translation.width - moved.width, height: v.translation.height - moved.height), shown: size); moved = v.translation
        }.onEnded { _ in moved = .zero })
        .simultaneousGesture(MagnifyGesture().onChanged { v in crop.zoom(by: v.magnification / larger); larger = v.magnification }.onEnded { _ in larger = 1 })
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement().accessibilityLabel(tr("Photo")).accessibilityAddTraits(.isImage)
        .accessibilityZoomAction { crop.zoom(by: $0.direction == .zoomIn ? 1.25 : 0.8) }
    }
}

/// Apple's own maker of pictures, one style at a time and only the three that work on this phone: nothing goes to a maker of
/// somebody else's. What it gives back is read, and its file thrown away.
private struct AppleDraws: ViewModifier {
    @Binding var look: LookStep.Look?
    var source: UIImage?
    var done: (LookStep.Look, UIImage) -> Void
    func body(content: Content) -> some View {
        let style = look?.style ?? .illustration
        content
            .imagePlaygroundSheet(isPresented: Binding { look != nil } set: { if !$0 { look = nil } }, sourceImage: source.map { Image(uiImage: $0) }) { file in
                let which = look; look = nil
                Task {
                    let data = try? Data(contentsOf: file); try? FileManager.default.removeItem(at: file)
                    if let which, let data, let p = await FaceCut.photo(data), let image = FaceCut.plain(FacePicture(image: p.image, face: nil)) { done(which, image) }
                }
            } onCancellation: { look = nil }
            .imagePlaygroundGenerationStyle(style, in: [style])
            .modifier(OfThisPerson())
    }
}
/// It may draw the person in the picture; without this it draws anybody.
private struct OfThisPerson: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.4, *) { content.imagePlaygroundOptions(Self.options) } else { content.imagePlaygroundPersonalizationPolicy(.enabled) }
    }
    @available(iOS 26.4, *) private static var options: ImagePlaygroundOptions { var o = ImagePlaygroundOptions(); o.personalization = .enabled; return o }
}

// MARK: Letters

private struct LetterSheet: View {
    var ground: FaceGround
    var attempt: Try
    var use: (UIImage) -> Void
    @Environment(Social.self) private var social
    @State private var text = ""
    @FocusState private var typing: Bool
    var body: some View {
        // Only what is shown is cut to two: a field that is changed while a Chinese or Japanese word is typed forgets the word.
        let letters = LetterFace.clean(text)
        Standing {
            VStack(alignment: .leading, spacing: 0) {
                PageTitle(tr("Your letters")).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                RoundPicture(image: LetterFace.picture(letters, on: ground), size: 120).overlay { Circle().stroke(Kit.ink.opacity(0.06)) }.frame(maxWidth: .infinity).padding(.top, Spacing.x24)
                SignField(icon: "textformat") {
                    TextField("", text: $text, prompt: Text(tr("One or two letters")).foregroundStyle(Kit.muted)).focused($typing).autocorrectionDisabled().textInputAutocapitalization(.characters).submitLabel(.done).accessibilityLabel(tr("One or two letters"))
                }
                .onTapGesture { typing = true }.padding(.top, Spacing.x24)
                if let problem = attempt.problem { Whole(problem).kitType(.secondary).padding(.top, Spacing.x12) }
                KitButton(text: tr("Use letters"), busy: attempt.busy, enabled: !letters.isEmpty) { use(LetterFace.picture(letters, on: ground)) }.padding(.top, Spacing.x24)
            }
            .foregroundStyle(Kit.ink)
        }
        .onAppear { if text.isEmpty { text = social.me.map { Person(id: "", name: $0.name).initials } ?? "" }; typing = true }
    }
}
