// GUI LAYER
//
// This device's position, for APRS beacons. The IC-705 does not send its own GPS
// position over the network, so the iPad's (or Mac's) location services are used.
// Permission is asked for the first time a beacon needs it.

import CoreLocation

struct DevicePosition: Equatable, Sendable {
    let latitude: Double
    let longitude: Double
    let accuracyMetres: Double
    let time: Date
}

@MainActor
final class LocationProvider: NSObject, ObservableObject, CLLocationManagerDelegate {

    @Published private(set) var position: DevicePosition?
    @Published private(set) var status: CLAuthorizationStatus = .notDetermined
    @Published private(set) var lastError: String?

    private let manager = CLLocationManager()
    private var wanted = false

    override init() {
        super.init()
        status = manager.authorizationStatus
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.distanceFilter = 50
    }

    var isDenied: Bool { status == .denied || status == .restricted }

    /// Starts following the position (asking permission if not yet asked).
    func start() {
        wanted = true
        if status == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else {
            manager.startUpdatingLocation()
        }
    }

    func stop() {
        wanted = false
        manager.stopUpdatingLocation()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last, last.horizontalAccuracy >= 0 else { return }
        let p = DevicePosition(latitude: last.coordinate.latitude, longitude: last.coordinate.longitude,
                               accuracyMetres: last.horizontalAccuracy, time: last.timestamp)
        Task { @MainActor in
            self.position = p
            self.lastError = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let text = error.localizedDescription
        Task { @MainActor in self.lastError = text }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let newStatus = manager.authorizationStatus
        Task { @MainActor in
            self.status = newStatus
            if self.wanted && !self.isDenied && newStatus != .notDetermined {
                self.manager.startUpdatingLocation()
            }
        }
    }
}
