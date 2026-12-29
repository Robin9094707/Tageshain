import CoreLocation
import Foundation
import Observation
import TageshainCore
import UserNotifications

/// Zentraler Notification Manager. Gleicht den Soll-Zustand aus `NotificationPlanner` mit iOS ab.
@MainActor
@Observable
final class NotificationService: NSObject {
    enum Action: Sendable {
        case complete(UUID), snooze(UUID, minutes: Int), tomorrow(UUID), open(NotificationKind, UUID)
    }

    private(set) var status: UNAuthorizationStatus = .notDetermined
    private(set) var timeSensitiveEnabled = false
    private(set) var pendingCount = 0
    private(set) var plannedUntil: Date?
    @ObservationIgnored var onAction: ((Action) async -> Void)?
    @ObservationIgnored private let center = UNUserNotificationCenter.current()

    func configure() {
        center.delegate = self
        let complete = UNNotificationAction(identifier: "complete", title: "Erledigen", icon: .init(systemImageName: "checkmark"))
        let five = UNNotificationAction(identifier: "snooze5", title: "In 5 Minuten", icon: .init(systemImageName: "clock"))
        let fifteen = UNNotificationAction(identifier: "snooze15", title: "In 15 Minuten", icon: .init(systemImageName: "clock.arrow.circlepath"))
        let tomorrow = UNNotificationAction(identifier: "tomorrow", title: "Morgen erinnern", icon: .init(systemImageName: "sunrise"))
        let open = UNNotificationAction(identifier: "open", title: "Öffnen", options: [.foreground])
        center.setNotificationCategories(Set(NotificationKind.allCases.map { kind in
            UNNotificationCategory(identifier: kind.rawValue, actions: kind == .reminder ? [complete, five, fifteen, tomorrow] : [open],
                                   intentIdentifiers: [], options: [])
        }))
    }

    func refreshStatus() async {
        let settings = await center.notificationSettings()
        status = settings.authorizationStatus
        timeSensitiveEnabled = settings.timeSensitiveSetting == .enabled
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        guard !ProcessInfo.processInfo.arguments.contains("-uitest") else { return false }
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        await refreshStatus()
        return granted
    }

    func clearDelivered() { center.removeAllDeliveredNotifications() }

    func sync(input: NotificationInput, calendar: WorkCalendar, locationRules: [LocationRule], places: [Place], badge: Int) async {
        await refreshStatus()
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }

        var requests: [UNNotificationRequest] = []
        // Ortsregeln ohne Filter übernimmt iOS vollständig selbst.
        for rule in locationRules where !rule.needsBackgroundEvaluation {
            guard let place = places.first(where: { $0.id == rule.placeID }) else { continue }
            let region = CLCircularRegion(center: .init(latitude: place.latitude, longitude: place.longitude),
                                          radius: max(100, place.radius), identifier: "tg.rule.\(rule.id)")
            region.notifyOnEntry = rule.event == .enter
            region.notifyOnExit = rule.event == .exit
            let key = "tg.loc." + StableID.uuid("\(rule.id)|\(place)|\(rule.event)|\(rule.repeats)|\(rule.message)").uuidString
            requests.append(UNNotificationRequest(identifier: key, content: content(rule: rule, place: place, preference: input.preferences["location"]),
                                                  trigger: UNLocationNotificationTrigger(region: region, repeats: rule.repeats)))
        }
        let planned = NotificationPlanner.plan(input, now: .now, calendar: calendar, limit: NotificationPlanner.systemLimit - requests.count)
        plannedUntil = planned.count + requests.count >= NotificationPlanner.systemLimit ? planned.last?.fireDate : nil
        for item in planned {
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = item.playsSound ? .default : nil
            content.categoryIdentifier = item.kind.rawValue
            content.interruptionLevel = item.isTimeSensitive ? .timeSensitive : .active
            content.userInfo = ["source": item.sourceID.uuidString]
            content.threadIdentifier = item.kind.rawValue
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: item.fireDate)
            requests.append(UNNotificationRequest(identifier: item.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }

        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("tg.") }
        let wanted = Set(requests.map(\.identifier))
        center.removePendingNotificationRequests(withIdentifiers: pending.filter { !wanted.contains($0) })
        let existing = Set(pending)
        for request in requests where !existing.contains(request.identifier) { try? await center.add(request) }
        pendingCount = requests.count
        try? await center.setBadgeCount(badge)
    }

    private func content(rule: LocationRule, place: Place?, preference: NotificationPreference?) -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = rule.message.isEmpty ? "Erinnerung am Ort" : rule.message
        content.body = place.map { "\(rule.event.title): \($0.name)" } ?? ""
        content.sound = preference?.playsSound ?? true ? .default : nil
        content.categoryIdentifier = NotificationKind.location.rawValue
        content.interruptionLevel = preference?.isTimeSensitive ?? false ? .timeSensitive : .active
        content.userInfo = ["source": rule.id.uuidString]
        return content
    }

    func deliverNow(rule: LocationRule, place: Place?, preference: NotificationPreference?) {
        guard preference?.isEnabled ?? true else { return }
        center.add(UNNotificationRequest(identifier: "tg.fired.\(UUID())", content: content(rule: rule, place: place, preference: preference), trigger: nil))
    }
}

extension NotificationService: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let content = response.notification.request.content
        guard let text = content.userInfo["source"] as? String, let id = UUID(uuidString: text) else { return }
        let action: Action
        switch response.actionIdentifier {
        case "complete": action = .complete(id)
        case "snooze5": action = .snooze(id, minutes: 5)
        case "snooze15": action = .snooze(id, minutes: 15)
        case "tomorrow": action = .tomorrow(id)
        case UNNotificationDismissActionIdentifier: return
        default: action = .open(NotificationKind(rawValue: content.categoryIdentifier) ?? .reminder, id)
        }
        await perform(action)
    }

    private func perform(_ action: Action) async { await onAction?(action) }
}
