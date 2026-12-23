import DeskCore

/// Formatting of text that goes into system notifications and permission guidance.
/// Fixed copy follows the current UI language; the reminder's own title/message is passed through untouched.
public enum NotificationCopy {
    /// Title for a due-reminder notification: the reminder's own configured name, never translated.
    public static func reminderTitle(reminderName: String) -> String {
        reminderName
    }

    /// Body for a due-reminder notification: the reminder's own configured message, never translated.
    public static func reminderBody(message: String) -> String {
        message
    }
}
