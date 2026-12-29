import Foundation
import DeskCore

/// All fixed UI copy lives here in Simplified Chinese and English.
/// User-written reminder names/messages are never translated.
public enum LocalizationKey: String, CaseIterable, Hashable, Sendable {
    case panelTitle
    case statusBarLabel
    case remainingLabelFormat
    case dueNow
    case remindersSectionTitle
    case actionDrinkCup
    case actionComplete
    case actionSnooze
    case customAmountPlaceholder
    case actionLogCustom
    case errorInvalidWaterAmount
    case permissionGuidance
}

public enum DeskLocalization {
    private static let tables: [AppLanguage: [LocalizationKey: String]] = [
        .zhHans: [
            .panelTitle: "黑巧吧",
            .statusBarLabel: "黑巧吧：点击打开提醒与随手记",
            .remainingLabelFormat: "还有 {time}",
            .dueNow: "到点了",
            .remindersSectionTitle: "提醒",
            .actionDrinkCup: "喝了一杯（250ml）",
            .actionComplete: "完成一次",
            .actionSnooze: "稍后提醒（5 分钟）",
            .customAmountPlaceholder: "自定义毫升数",
            .actionLogCustom: "记录",
            .errorInvalidWaterAmount: "请输入正整数毫升数",
            .permissionGuidance: "系统通知已关闭，无法弹出提醒。请到「系统设置 › 通知」中为黑巧吧开启通知；倒计时仍会在此显示。",
        ],
        .en: [
            .panelTitle: "HeiQiaoBa",
            .statusBarLabel: "HeiQiaoBa: open reminders and entries",
            .remainingLabelFormat: "{time} left",
            .dueNow: "Due now",
            .remindersSectionTitle: "Reminders",
            .actionDrinkCup: "Drank a cup (250ml)",
            .actionComplete: "Done",
            .actionSnooze: "Snooze 5 min",
            .customAmountPlaceholder: "Custom ml",
            .actionLogCustom: "Log",
            .errorInvalidWaterAmount: "Enter a whole number of milliliters",
            .permissionGuidance: "Notifications are off, so reminders can't pop up. Turn on notifications for HeiQiaoBa Desk in System Settings › Notifications; countdowns still appear here.",
        ],
    ]

    public static func string(_ key: LocalizationKey, language: AppLanguage) -> String {
        guard let value = tables[language]?[key] else {
            assertionFailure("Missing localization for \(key.rawValue) in \(language.rawValue)")
            return key.rawValue
        }
        return value
    }

    /// Keys present for a language; used by tests to guarantee zh-Hans and en stay in lockstep.
    public static func keys(for language: AppLanguage) -> Set<String> {
        Set((tables[language] ?? [:]).keys.map(\.rawValue))
    }

    public static func formatted(_ key: LocalizationKey, language: AppLanguage, arguments: [String: String]) -> String {
        var result = string(key, language: language)
        for (name, value) in arguments {
            result = result.replacingOccurrences(of: "{\(name)}", with: value)
        }
        return result
    }

    /// Remaining wall-clock time as mm:ss (or h:mm:ss when an hour or more remains).
    public static func remainingTime(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let secs = clamped % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }
}
