import CoreMotion
import Foundation
import Observation
import TageshainCore

/// Lage des Geräts für die Wasserwaage. Läuft nur, solange sie offen ist, und zeichnet nichts auf.
@MainActor
@Observable
final class MotionService {
    private(set) var angles: LevelAngles?
    private(set) var isAvailable = true
    @ObservationIgnored private let manager = CMMotionManager()
    @ObservationIgnored private var smooth: (x: Double, y: Double, z: Double)?

    func start() {
        guard manager.isDeviceMotionAvailable else {
            #if targetEnvironment(simulator)
            // Der Simulator hat keinen Lagesensor. Feste Beispielwerte machen die Oberfläche prüfbar.
            angles = ProcessInfo.processInfo.arguments.contains("-edge") ? LevelAngles(mode: .edge, x: -2.4) : LevelAngles(mode: .flat, x: 1.2, y: -0.6)
            #else
            isAvailable = false
            #endif
            return
        }
        manager.deviceMotionUpdateInterval = 1 / 40
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let g = motion?.gravity else { return }
            MainActor.assumeIsolated { self?.update(g.x, g.y, g.z) }
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        smooth = nil
    }

    /// Leicht geglättet, damit die Zahl ruhig steht und die Blase trotzdem sofort folgt.
    private func update(_ x: Double, _ y: Double, _ z: Double) {
        let old = smooth ?? (x, y, z), k = 0.18
        let new = (x: old.x + (x - old.x) * k, y: old.y + (y - old.y) * k, z: old.z + (z - old.z) * k)
        smooth = new
        angles = LevelAngles(gravityX: new.x, y: new.y, z: new.z, previous: angles?.mode)
    }
}
