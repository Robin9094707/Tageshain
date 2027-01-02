import SwiftUI
import TageshainCore
import XCTest
@testable import Tageshain

@MainActor
final class SceneTests: XCTestCase {
    private func image(_ scene: DayScene, t: Double) throws -> UIImage {
        let hour = scene.phase.sampleHour
        let accent = Color(hex: Theme.palette(for: AppearanceSettings(), hour: hour).accentHex)
        return try XCTUnwrap(ImageRenderer(content: SceneView(scene: scene, hour: hour, accent: accent, t: t).frame(width: 402, height: 874)).uiImage)
    }

    /// Jede Szene zeichnet sich, bewegt sich und unterscheidet sich von den anderen derselben Tageszeit.
    func testEverySceneDrawsAndMoves() throws {
        let folder = ProcessInfo.processInfo.environment["SCENE_DIR"].map { URL(filePath: $0) }
        for phase in DayPhase.allCases {
            var seen = Set<Data>()
            for motif in phase.motifs {
                let scene = DayScene(phase: phase, motif: motif)
                let early = try XCTUnwrap(image(scene, t: 2.2).pngData()), late = try XCTUnwrap(image(scene, t: 2.8).pngData())
                XCTAssertNotEqual(early, late, "\(scene.id) bewegt sich nicht")
                XCTAssertTrue(seen.insert(early).inserted, "\(scene.id) gleicht einer anderen Szene")
                if let folder { try early.write(to: folder.appending(path: "\(DayPhase.allCases.firstIndex(of: phase)!)-\(scene.id).png")) }
            }
        }
    }
}
