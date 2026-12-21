import CoreLocation
import CoreMotion
import Observation

/// What the person has allowed. Location is needed to record; Motion and Health only add to it.
enum Permission: Equatable, Sendable { case notAsked, denied, restricted, approximate, allowed, unavailable }

/// The questions an outing asks before it starts. A protocol, so tests can answer them.
@MainActor protocol Asking: AnyObject {
    var location: Permission { get }
    var motion: Permission { get }
    /// Called whenever the location permission changes, also from Settings.
    var changed: () -> Void { get set }
    func askLocation()
    func askPrecise() async
    func askMotion() async
}

@MainActor final class PhonePermissions: NSObject, Asking, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private lazy var pedometer = CMPedometer()
    var changed: () -> Void = {}

    override init() { super.init(); manager.delegate = self }

    var location: Permission { Self.read(manager.authorizationStatus, manager.accuracyAuthorization) }
    static func read(_ status: CLAuthorizationStatus, _ accuracy: CLAccuracyAuthorization) -> Permission {
        switch status {
        case .notDetermined: .notAsked
        case .restricted: .restricted
        case .denied: .denied
        default: accuracy == .fullAccuracy ? .allowed : .approximate
        }
    }
    var motion: Permission {
        guard CMPedometer.isStepCountingAvailable() else { return .unavailable }
        return switch CMPedometer.authorizationStatus() {
        case .notDetermined: .notAsked
        case .restricted: .restricted
        case .denied: .denied
        default: .allowed
        }
    }

    func askLocation() { manager.requestWhenInUseAuthorization() }
    /// Precise for this outing only; the setting stays as the person left it.
    func askPrecise() async { try? await manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "Outing") }
    /// iOS asks about Motion the first time steps are read; the answer to the read comes once the person has answered.
    func askMotion() async {
        guard motion == .notAsked else { return }
        await withCheckedContinuation { done in
            pedometer.queryPedometerData(from: .now - 60, to: .now) { @Sendable _, _ in done.resume() }
        }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { MainActor.assumeIsolated { changed() } }
}
