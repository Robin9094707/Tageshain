import BackgroundTasks
import CoreSpotlight
import Foundation
import LocalAuthentication
import Observation
import StoreKit
import SwiftUI
import TageshainCore
import UIKit

// MARK: Haptik

@MainActor
enum Haptics {
    enum Kind { case success, selection, warning }
    static var isEnabled = true

    static func play(_ kind: Kind) {
        guard isEnabled else { return }
        switch kind {
        case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .selection: UISelectionFeedbackGenerator().selectionChanged()
        }
    }
}

// MARK: Schutz mit Face ID oder Gerätecode

@MainActor
@Observable
final class PrivacyLock {
    var isUnlocked = true
    var isTherapyUnlocked = false

    static var isAvailable: Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) }
    static var biometryName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        default: return "Gerätecode"
        }
    }

    func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return false }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }

    func lockAll(app: Bool) {
        isTherapyUnlocked = false
        if app { isUnlocked = false }
    }
}

// MARK: Freiwillige Unterstützung

@MainActor
@Observable
final class TipStore {
    static let productIDs = ["de.rj.tageshain.tip.small", "de.rj.tageshain.tip.medium", "de.rj.tageshain.tip.large", "de.rj.tageshain.tip.extra"]
    enum Message: Equatable { case thanks, pending, failed }

    private(set) var products: [Product] = []
    private(set) var isLoading = false
    private(set) var purchasing: String?
    var message: Message?
    @ObservationIgnored private var updates: Task<Void, Never>?

    /// Erst beim Öffnen der Unterstützungsseite; vorher entsteht keine Verbindung zum App Store.
    func load() async {
        if updates == nil {
            updates = Task { [weak self] in
                for await result in Transaction.updates {
                    if case .verified(let transaction) = result {
                        await transaction.finish()
                        self?.message = .thanks
                    }
                }
            }
        }
        isLoading = true
        defer { isLoading = false }
        products = ((try? await Product.products(for: Self.productIDs)) ?? []).sorted { $0.price < $1.price }
        for await result in Transaction.unfinished {
            if case .verified(let transaction) = result { await transaction.finish() }
        }
    }

    func purchase(_ product: Product) async {
        purchasing = product.id
        defer { purchasing = nil }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                message = .thanks
            case .success(.unverified): message = .failed
            case .pending: message = .pending
            case .userCancelled: break
            @unknown default: break
            }
        } catch { message = .failed }
    }
}

// MARK: Spotlight (nur nicht sensible Inhalte, standardmäßig aus)

@MainActor
enum SpotlightService {
    private static var lastSignature = 0

    static func sync(_ model: AppModel) {
        guard model.settings.spotlightEnabled, CSSearchableIndex.isIndexingAvailable() else {
            if lastSignature != 0 { removeAll() }
            return
        }
        var items: [(String, String, String)] = model.openReminders.prefix(300).map { ("reminders/\($0.id)", $0.title, "Erinnerung") }
        items += model.shoppingLists.filter { !$0.isArchived }.map { ("shopping/\($0.id)", $0.name, "Einkaufsliste") }
        items += model.routines.map { ("routines/\($0.id)", $0.name, "Routine") }
        var hasher = Hasher()
        items.forEach { hasher.combine($0.0); hasher.combine($0.1) }
        let signature = hasher.finalize()
        guard signature != lastSignature else { return }
        lastSignature = signature
        let searchable = items.map { id, title, kind in
            let attributes = CSSearchableItemAttributeSet(contentType: .content)
            attributes.title = title
            attributes.contentDescription = kind
            return CSSearchableItem(uniqueIdentifier: id, domainIdentifier: "tageshain", attributeSet: attributes)
        }
        Task {
            try? await CSSearchableIndex.default().deleteSearchableItems(withDomainIdentifiers: ["tageshain"])
            try? await CSSearchableIndex.default().indexSearchableItems(searchable)
        }
    }

    static func removeAll() {
        lastSignature = 0
        Task { try? await CSSearchableIndex.default().deleteSearchableItems(withDomainIdentifiers: ["tageshain"]) }
    }
}

// MARK: Hintergrundaktualisierung (Best Effort, niemals Voraussetzung für Wecker)

enum BackgroundRefresh {
    static let identifier = "de.rj.tageshain.refresh"

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = .now.addingTimeInterval(6 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }
}
