import Foundation
import UserNotifications
import DeskCore
import DeskLocalization

/// Whether the system will show our notifications. Mirrors `UNAuthorizationStatus` without leaking it to the panel.
enum NotificationPermission: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
}

/// Delivers notification intents produced by the core through `UNUserNotificationCenter`.
/// Also owns the "ask only once" policy and the click callback.
final class NotificationCenterAdapter: NSObject, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    private let reminderIdentifierPrefix = "heiqiaoba-desk.reminder."
    private let categoryIdentifier = "HEIQIAOBA_DESK_REMINDER"

    /// Called on the main queue when the user clicks a delivered notification for a reminder.
    var onReminderClicked: ((UUID) -> Void)?
    /// Called on the main queue whenever the resolved permission changes after a request.
    var onPermissionChanged: ((NotificationPermission) -> Void)?

    override init() {
        super.init()
        center.delegate = self
        // Deliberately no action buttons: tapping the notification only opens the panel.
        let category = UNNotificationCategory(identifier: categoryIdentifier, actions: [], intentIdentifiers: [], options: [])
        center.setNotificationCategories([category])
    }

    /// Ask for permission only on the very first run; never prompt again after a denial.
    func requestAuthorizationOnceIfNeeded() {
        center.getNotificationSettings { [weak self] settings in
            guard let self else { return }
            if settings.authorizationStatus == .notDetermined {
                self.center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                    self.report(granted ? .authorized : .denied)
                }
            } else {
                self.report(Self.map(settings.authorizationStatus))
            }
        }
    }

    /// Refresh the cached permission state without ever prompting (e.g. when the panel opens).
    func refreshPermissionState() {
        center.getNotificationSettings { [weak self] settings in
            self?.report(Self.map(settings.authorizationStatus))
        }
    }

    func deliver(_ intents: [NotificationIntent]) {
        for intent in intents where intent.kind == .reminderDue {
            let content = UNMutableNotificationContent()
            content.title = NotificationCopy.reminderTitle(reminderName: intent.title)
            content.body = NotificationCopy.reminderBody(message: intent.message)
            content.sound = .default
            content.categoryIdentifier = categoryIdentifier
            let identifier = reminderIdentifierPrefix + (intent.reminderID?.uuidString ?? UUID().uuidString)
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
            // Posting requires authorization; when denied or not determined the system silently drops it.
            center.add(request)
        }
    }

    private func report(_ permission: NotificationPermission) {
        DispatchQueue.main.async { [weak self] in
            self?.onPermissionChanged?(permission)
        }
    }

    private static func map(_ status: UNAuthorizationStatus) -> NotificationPermission {
        switch status {
        case .authorized, .provisional, .ephemeral:
            return .authorized
        case .denied:
            return .denied
        case .notDetermined:
            return .notDetermined
        @unknown default:
            return .notDetermined
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// Show notifications even while the app is frontmost / panel is open.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        let identifier = response.notification.request.identifier
        if identifier.hasPrefix(reminderIdentifierPrefix),
           let id = UUID(uuidString: String(identifier.dropFirst(reminderIdentifierPrefix.count))) {
            DispatchQueue.main.async { [weak self] in
                self?.onReminderClicked?(id)
            }
        }
        completionHandler()
    }
}
