import Foundation
import Combine
import DeskCore
import DeskLocalization

/// Draft of the "add/edit reminder" form. UI-only; validated by the core on save.
struct ReminderDraft: Equatable {
    var name: String = ""
    var message: String = ""
    var intervalChoice: IntervalChoice = .preset(30)
    var customIntervalText: String = ""
    var recordsWater: Bool = false

    enum IntervalChoice: Equatable {
        case preset(Int)
        case custom
    }

    static let presetMinutes = [15, 30, 45, 60]

    static func make(from reminder: ReminderSnapshot) -> ReminderDraft {
        var draft = ReminderDraft()
        draft.name = reminder.name
        draft.message = reminder.message
        draft.recordsWater = reminder.recordsWater
        if presetMinutes.contains(reminder.intervalMinutes) {
            draft.intervalChoice = .preset(reminder.intervalMinutes)
        } else {
            draft.intervalChoice = .custom
            draft.customIntervalText = String(reminder.intervalMinutes)
        }
        return draft
    }

    /// The interval to submit, or nil to leave the interval unchanged while editing.
    var intervalInput: IntervalInput {
        switch intervalChoice {
        case .preset(let minutes):
            return .minutes(minutes)
        case .custom:
            return .custom(customIntervalText)
        }
    }
}

/// Which sub-view the popover currently shows; the panel stays compact by keeping management in a sub-view.
enum PanelRoute: Equatable {
    case home
    case manage
    /// Editing (or adding when `editingID` is nil) inside the management sub-view.
    case editor(editingID: UUID?)
}

/// View model for the popover. Owns UI-only state (drafts, per-row errors, selected reminder,
/// cached permission, current route) and forwards user actions to the core engine. Contains no domain rules.
final class PanelModel: ObservableObject {
    @Published private(set) var snapshot: DeskSnapshot
    @Published var customAmounts: [UUID: String] = [:]
    @Published private(set) var amountErrors: [UUID: LocalizationKey] = [:]
    @Published var permission: NotificationPermission = .notDetermined
    @Published var selectedReminderID: UUID?
    @Published var route: PanelRoute = .home
    @Published var draft = ReminderDraft()
    @Published var editorError: LocalizationKey?
    @Published var pendingDeleteID: UUID?

    private let engine: DeskEngine
    private var pendingIntents: [NotificationIntent] = []

    init(engine: DeskEngine) {
        self.engine = engine
        self.snapshot = engine.snapshot()
    }

    /// Called by the shell on every wall-clock tick and whenever the panel opens.
    /// Newly produced notification intents are queued for the shell to deliver.
    func refresh() {
        let outcome = engine.evaluate()
        pendingIntents.append(contentsOf: outcome.intents)
        snapshot = engine.snapshot()
    }

    /// Hands over intents accumulated since the last call.
    func takePendingIntents() -> [NotificationIntent] {
        let intents = pendingIntents
        pendingIntents = []
        return intents
    }

    func select(_ reminderID: UUID) {
        selectedReminderID = reminderID
    }

    // MARK: - Row actions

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

    // MARK: - Pause / resume

    func togglePaused(_ reminder: ReminderSnapshot) {
        if reminder.isPaused {
            _ = engine.resume(reminderID: reminder.id)
        } else {
            _ = engine.pause(reminderID: reminder.id)
        }
        amountErrors[reminder.id] = nil
        snapshot = engine.snapshot()
    }

    // MARK: - Manage reminders sub-view

    func openManage() {
        editorError = nil
        pendingDeleteID = nil
        route = .manage
    }

    func closeManage() {
        editorError = nil
        pendingDeleteID = nil
        route = .home
    }

    func beginAdd() {
        draft = ReminderDraft()
        editorError = nil
        route = .editor(editingID: nil)
    }

    func beginEdit(_ reminderID: UUID) {
        guard let reminder = snapshot.reminders.first(where: { $0.id == reminderID }) else { return }
        draft = ReminderDraft.make(from: reminder)
        editorError = nil
        route = .editor(editingID: reminderID)
    }

    func cancelEditor() {
        editorError = nil
        route = .manage
    }

    /// Returns true when the reminder was saved and the editor closed.
    @discardableResult
    func saveDraft() -> Bool {
        let outcome: ActionOutcome
        switch route {
        case .editor(editingID: nil):
            let minutes: Int?
            switch draft.intervalChoice {
            case .preset(let preset): minutes = preset
            case .custom: minutes = DeskEngine.parseIntervalMinutes(draft.customIntervalText)
            }
            guard let minutes else {
                editorError = .errorInvalidInterval
                return false
            }
            outcome = engine.addReminder(name: draft.name, message: draft.message, intervalMinutes: minutes, recordsWater: draft.recordsWater)
        case .editor(let editingID?):
            outcome = engine.updateReminder(reminderID: editingID, name: draft.name, message: draft.message, intervalInput: draft.intervalInput, recordsWater: draft.recordsWater)
        default:
            return false
        }
        if let rejection = outcome.rejection {
            editorError = PanelModel.localizationKey(for: rejection)
            return false
        }
        editorError = nil
        snapshot = engine.snapshot()
        route = .manage
        return true
    }

    func requestDelete(_ reminderID: UUID) {
        pendingDeleteID = reminderID
    }

    func cancelDelete() {
        pendingDeleteID = nil
    }

    func confirmDelete(_ reminderID: UUID) {
        pendingDeleteID = nil
        guard engine.deleteReminder(reminderID: reminderID).rejection == nil else { return }
        if selectedReminderID == reminderID { selectedReminderID = nil }
        customAmounts[reminderID] = nil
        amountErrors[reminderID] = nil
        snapshot = engine.snapshot()
        if case .editor(let editingID?) = route, editingID == reminderID {
            route = .manage
        }
    }

    static func localizationKey(for rejection: ActionRejection) -> LocalizationKey {
        switch rejection {
        case .invalidName: return .errorNameRequired
        case .invalidMessage: return .errorMessageRequired
        case .invalidInterval: return .errorInvalidInterval
        case .invalidWaterAmount: return .errorInvalidWaterAmount
        case .reminderNotFound, .snoozeRequiresDue: return .errorInvalidInterval
        }
    }
}
