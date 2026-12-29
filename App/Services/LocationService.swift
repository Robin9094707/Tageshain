import CoreLocation
import Foundation
import Observation
import TageshainCore
import UIKit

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

    /// Meldet jede Änderung der Erlaubnis, damit die Überwachung sofort angepasst wird.
    @ObservationIgnored var onStatusChange: (() -> Void)?
    private static let askedKey = "location.askedAlways"
    /// iOS zeigt die Frage nach „Immer“ nur ein einziges Mal; danach hilft nur der Weg über die Einstellungen.
    private(set) var hasAskedAlways = UserDefaults.standard.bool(forKey: LocationService.askedKey)
    var canAskAlways: Bool { status == .authorizedWhenInUse && !hasAskedAlways }

    /// Fragt der Reihe nach: zuerst „Beim Verwenden“, danach bei Bedarf „Immer“.
    func request(always: Bool) async {
        if status == .notDetermined {
            // Wurde die Erlaubnis zurückgesetzt, fragt iOS auch wieder nach „Immer“.
            hasAskedAlways = false
            UserDefaults.standard.removeObject(forKey: Self.askedKey)
            manager.requestWhenInUseAuthorization()
            for _ in 0..<240 where status == .notDetermined { try? await Task.sleep(for: .milliseconds(500)) }
        }
        guard always, canAskAlways else { return }
        // Der erste Hinweis muss ganz verschwunden sein, bevor iOS den zweiten zeigt.
        await waitUntil(isActive: true, seconds: 10)
        try? await Task.sleep(for: .milliseconds(600))
        manager.requestAlwaysAuthorization()
        // Nur merken, wenn iOS wirklich gefragt hat. Sonst bleibt die Taste zum erneuten Versuch stehen.
        guard await waitUntil(isActive: false, seconds: 5) || status == .authorizedAlways else { return }
        hasAskedAlways = true
        UserDefaults.standard.set(true, forKey: Self.askedKey)
    }

    /// Solange iOS einen Hinweis zeigt, ist die App nicht aktiv.
    @discardableResult
    private func waitUntil(isActive: Bool, seconds: Int) async -> Bool {
        for _ in 0..<seconds * 10 {
            if (UIApplication.shared.applicationState == .active) == isActive { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return false
    }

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
            await request(always: false)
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
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let old = status
        refreshStatus()
        if old != status { onStatusChange?() }
    }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { finish(locations.last?.coordinate) }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { finish(nil) }
    func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) { report(region, .enter) }
    func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) { report(region, .exit) }

    private func report(_ region: CLRegion, _ event: LocationRule.Event) {
        guard region.identifier.hasPrefix("tg.place."), let id = UUID(uuidString: String(region.identifier.dropFirst(9))) else { return }
        onEvent?(id, event)
    }
}
