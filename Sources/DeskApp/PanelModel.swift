import Foundation
import Combine
import DeskCore
import DeskLocalization

/// View model for the popover. Owns UI-only state (custom amount drafts, per-row errors)
/// and forwards user actions to the core engine. Contains no domain rules.
final class PanelModel: ObservableObject {
    @Published private(set) var snapshot: DeskSnapshot
    @Published var customAmounts: [UUID: String] = [:]
    @Published private(set) var amountErrors: [UUID: LocalizationKey] = [:]

    private let engine: DeskEngine

    init(engine: DeskEngine) {
        self.engine = engine
        self.snapshot = engine.snapshot()
    }

    /// Called by the shell on every wall-clock tick and whenever the panel opens.
    func refresh() {
        _ = engine.evaluate()
        snapshot = engine.snapshot()
    }

    func drinkCup(_ reminder: ReminderSnapshot) {
        amountErrors[reminder.id] = nil
        _ = engine.complete(reminderID: reminder.id, waterInput: .cup)
        customAmounts[reminder.id] = ""
        snapshot = engine.snapshot()
    }

    func completeOnce(_ reminder: ReminderSnapshot) {
        _ = engine.complete(reminderID: reminder.id)
        snapshot = engine.snapshot()
    }

    func logCustomAmount(_ reminder: ReminderSnapshot) {
        let text = customAmounts[reminder.id] ?? ""
        let outcome = engine.complete(reminderID: reminder.id, waterInput: .custom(text))
        if outcome.rejection == .invalidWaterAmount {
            amountErrors[reminder.id] = .errorInvalidWaterAmount
            return
        }
        amountErrors[reminder.id] = nil
        customAmounts[reminder.id] = ""
        snapshot = engine.snapshot()
    }

    func snooze(_ reminder: ReminderSnapshot) {
        let outcome = engine.snooze(reminderID: reminder.id)
        if outcome.rejection == nil {
            amountErrors[reminder.id] = nil
        }
        snapshot = engine.snapshot()
    }

    func clearError(for reminder: ReminderSnapshot) {
        amountErrors[reminder.id] = nil
    }
}
