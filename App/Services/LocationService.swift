import CoreLocation
import Foundation
import Observation
import TageshainCore

/// Energiesparende Ortsüberwachung. Kein dauerhaftes GPS, kein Verlauf.
@MainActor
@Observable
final class LocationService: NSObject {
    private(set) var status: CLAuthorizationStatus = .notDetermined
    private(set) var isPrecise = true
    /// Aktuell tatsächlich überwachte Regeln.
    private(set) var activeRuleIDs: Set<UUID> = []
    private(set) var isLocating = false
    @ObservationIgnored var onEvent: ((UUID, LocationRule.Event) -> Void)?
    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var locationCallback: ((CLLocationCoordinate2D?) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        refreshStatus()
    }

    var canMonitorInForegroundMode: Bool { status == .authorizedWhenInUse || status == .authorizedAlways }

    func refreshStatus() {
        status = manager.authorizationStatus
        isPrecise = manager.accuracyAuthorization == .fullAccuracy
    }

    func requestWhenInUse() { manager.requestWhenInUseAuthorization() }
    func requestAlways() { manager.requestAlwaysAuthorization() }

    /// Startet und beendet Regionen passend zu den Regeln und liefert die aktive Auswahl.
    func sync(rules: [LocationRule], places: [Place]) -> [LocationRule] {
        refreshStatus()
        guard canMonitorInForegroundMode else {
            activeRuleIDs = []
            return []
        }
        let near = manager.location.map { (lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }
        let selected = RegionPriority.select(rules, places: places, near: near)
        let usable = selected.filter { !$0.needsBackgroundEvaluation || status == .authorizedAlways }
        activeRuleIDs = Set(usable.map(\.id))

        let managed = Set(usable.filter(\.needsBackgroundEvaluation).map(\.placeID))
        for region in manager.monitoredRegions where region.identifier.hasPrefix("tg.place.") {
            let id = UUID(uuidString: String(region.identifier.dropFirst(9)))
            let place = places.first { $0.id == id }
            let unchanged = (region as? CLCircularRegion).map { r in
                place.map { abs($0.latitude - r.center.latitude) < 0.00001 && abs($0.longitude - r.center.longitude) < 0.00001 && max(100, $0.radius) == r.radius } ?? false
            } ?? false
            if id.map(managed.contains) != true || !unchanged { manager.stopMonitoring(for: region) }
        }
        let running = Set(manager.monitoredRegions.map(\.identifier))
        for place in places where managed.contains(place.id) && !running.contains("tg.place.\(place.id)") {
            manager.startMonitoring(for: CLCircularRegion(center: .init(latitude: place.latitude, longitude: place.longitude),
                                                          radius: max(100, place.radius), identifier: "tg.place.\(place.id)"))
        }
        return usable
    }

    /// Einmalige Standortabfrage, nur auf ausdrücklichen Wunsch.
    func currentCoordinate() async -> CLLocationCoordinate2D? {
        if status == .notDetermined {
            requestWhenInUse()
            for _ in 0..<60 where status == .notDetermined { try? await Task.sleep(for: .milliseconds(500)) }
        }
        guard canMonitorInForegroundMode, locationCallback == nil else { return nil }
        isLocating = true
        defer { isLocating = false }
        return await withCheckedContinuation { continuation in
            locationCallback = { continuation.resume(returning: $0) }
            manager.requestLocation()
        }
    }

    private func finish(_ coordinate: CLLocationCoordinate2D?) {
        let callback = locationCallback
        locationCallback = nil
        callback?(coordinate)
    }
}

extension LocationService: @preconcurrency CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { refreshStatus() }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { finish(locations.last?.coordinate) }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { finish(nil) }
    func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) { report(region, .enter) }
    func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) { report(region, .exit) }

    private func report(_ region: CLRegion, _ event: LocationRule.Event) {
        guard region.identifier.hasPrefix("tg.place."), let id = UUID(uuidString: String(region.identifier.dropFirst(9))) else { return }
        onEvent?(id, event)
    }
}
