import SwiftUI
import UIKit

/// What holding the app's icon on the Home Screen offers, as Google's app does it (Mario, 2026-12-29).
enum QuickAction: String, CaseIterable, Sendable {
    /// The first one stands nearest to the finger.
    case search, workout, mornings, icon

    @MainActor var words: String {
        switch self {
        case .search: tr("Search places")
        case .workout: tr("Start a workout")
        case .mornings: tr("Best mornings")
        case .icon: tr("Change App Icon")
        }
    }
    var sign: String {
        switch self {
        case .search: "magnifyingglass"
        case .workout: "figure.run"
        case .mornings: "sun.horizon"
        case .icon: "square.3.layers.3d"
        }
    }

    // MARK: What was tapped

    @MainActor @Observable fileprivate final class Taps {
        var pressed: QuickAction?
        var asked: QuickAction?
    }
    @MainActor private static let taps = Taps()
    /// Tapped, and not looked at yet. `KeepsRecording` takes it, closes what is open and does the workout and the icons itself.
    @MainActor static var pressed: QuickAction? { get { taps.pressed } set { taps.pressed = newValue } }
    /// What is left for a page to open, once that page is there with nothing over it.
    @MainActor static var asked: QuickAction? { get { taps.asked } set { taps.asked = newValue } }
    /// True once, for the page that does it:
    /// `.onChange(of: QuickAction.asked, initial: true) { if QuickAction.takes(.search) { … } }`
    @MainActor static func takes(_ what: QuickAction) -> Bool {
        guard asked == what else { return false }
        asked = nil
        return true
    }

    // MARK: The Home Screen

    @MainActor static var items: [UIApplicationShortcutItem] {
        allCases.map { UIApplicationShortcutItem(type: $0.rawValue, localizedTitle: $0.words, localizedSubtitle: nil, icon: UIApplicationShortcutIcon(systemImageName: $0.sign)) }
    }
    /// One this copy of the app does not know, from before an update, opens the app and nothing else.
    @MainActor @discardableResult static func press(_ item: UIApplicationShortcutItem?) -> Bool {
        guard let what = item.flatMap({ QuickAction(rawValue: $0.type) }) else { return false }
        pressed = what
        return true
    }
}

/// Puts the actions on the icon, in the language of the app and anew when that changes.
final class IconHeld: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        name(application)
        #if DEBUG
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return true }
        // -held icon: as if that had been tapped on the Home Screen, one second after the start.
        if let what = UserDefaults.standard.string(forKey: "held").flatMap(QuickAction.init) { Task { try? await Task.sleep(for: .seconds(1)); QuickAction.pressed = what } }
        #endif
        // About the worn icon the phone has the last word.
        Task { await Wardrobe.shared.settle() }
        return true
    }
    private func name(_ application: UIApplication) {
        withObservationTracking {
            _ = TongueNow.shared.code
            application.shortcutItems = QuickAction.items
        } onChange: { Task { @MainActor [weak self] in self?.name(application) } }
    }
    /// SwiftUI hears of links, and never of these. It keeps its own delegate and passes on what it does not do itself.
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let scene = UISceneConfiguration(name: nil, sessionRole: session.role)
        if session.role == .windowApplication { scene.delegateClass = IconHeldScene.self }
        return scene
    }
}

final class IconHeldScene: NSObject, UIWindowSceneDelegate {
    /// The tap opened the app.
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) { QuickAction.press(options.shortcutItem) }
    /// The app was open already.
    func windowScene(_ windowScene: UIWindowScene, performActionFor item: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) { completionHandler(QuickAction.press(item)) }
}
