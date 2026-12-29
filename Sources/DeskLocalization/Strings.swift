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
    case pausedStatus
    case actionPause
    case actionResume
    case manageButton
    case backButton
    case manageTitle
    case addReminderButton
    case actionEdit
    case actionDelete
    case actionSave
    case actionCancel
    case fieldName
    case fieldMessage
    case fieldMessagePlaceholder
    case fieldNamePlaceholder
    case fieldInterval
    case intervalCustomOption
    case intervalMinutesFormat
    case fieldRecordsWater
    case editorAddTitle
    case editorEditTitle
    case deleteConfirmFormat
    case errorNameRequired
    case errorMessageRequired
    case errorInvalidInterval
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
            .pausedStatus: "已暂停",
            .actionPause: "暂停",
            .actionResume: "恢复",
            .manageButton: "管理提醒",
            .backButton: "返回",
            .manageTitle: "管理提醒",
            .addReminderButton: "新增提醒",
            .actionEdit: "编辑",
            .actionDelete: "删除",
            .actionSave: "保存",
            .actionCancel: "取消",
            .fieldName: "名称",
            .fieldMessage: "提醒文案",
            .fieldMessagePlaceholder: "到点通知里显示的文字",
            .fieldNamePlaceholder: "例如：喝水",
            .fieldInterval: "提醒间隔",
            .intervalCustomOption: "自定义",
            .intervalMinutesFormat: "{minutes} 分钟",
            .fieldRecordsWater: "记录饮水量",
            .editorAddTitle: "新增提醒",
            .editorEditTitle: "编辑提醒",
            .deleteConfirmFormat: "删除「{name}」？",
            .errorNameRequired: "请输入名称",
            .errorMessageRequired: "请输入提醒文案",
            .errorInvalidInterval: "间隔必须是 5 分钟的正整数倍",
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
            .pausedStatus: "Paused",
            .actionPause: "Pause",
            .actionResume: "Resume",
            .manageButton: "Manage reminders",
            .backButton: "Back",
            .manageTitle: "Manage reminders",
            .addReminderButton: "Add reminder",
            .actionEdit: "Edit",
            .actionDelete: "Delete",
            .actionSave: "Save",
            .actionCancel: "Cancel",
            .fieldName: "Name",
            .fieldMessage: "Message",
            .fieldMessagePlaceholder: "Text shown in the due notification",
            .fieldNamePlaceholder: "e.g. Drink water",
            .fieldInterval: "Interval",
            .intervalCustomOption: "Custom",
            .intervalMinutesFormat: "{minutes} min",
            .fieldRecordsWater: "Track water intake",
            .editorAddTitle: "Add reminder",
            .editorEditTitle: "Edit reminder",
            .deleteConfirmFormat: "Delete “{name}”?",
            .errorNameRequired: "Enter a name",
            .errorMessageRequired: "Enter a message",
            .errorInvalidInterval: "Interval must be a positive multiple of 5 minutes",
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
