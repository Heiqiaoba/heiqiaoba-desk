import Foundation

/// Time source injected into the core so tests control the wall clock.
public protocol Clock {
    var now: Date { get }
}

public struct SystemClock: Clock {
    public init() {}
    public var now: Date { Date() }
}

/// Interface language. Simplified Chinese is the default.
public enum AppLanguage: String, Codable, Equatable, Sendable {
    case zhHans
    case en
}

/// A configurable reminder item ("提醒项").
public struct Reminder: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var message: String
    public var intervalMinutes: Int
    public var recordsWater: Bool
    public var isPaused: Bool
    /// The absolute wall-clock instant this reminder is next due.
    public var nextDueAt: Date
    /// The pending due boundary already announced to the user; nil when no nudge is outstanding.
    public var announcedDueAt: Date?

    public init(id: UUID = UUID(), name: String, message: String, intervalMinutes: Int, recordsWater: Bool, isPaused: Bool = false, nextDueAt: Date, announcedDueAt: Date? = nil) {
        self.id = id
        self.name = name
        self.message = message
        self.intervalMinutes = intervalMinutes
        self.recordsWater = recordsWater
        self.isPaused = isPaused
        self.nextDueAt = nextDueAt
        self.announcedDueAt = announcedDueAt
    }
}

/// One completion of a reminder. A water completion ("喝水事件") carries milliliters; others do not.
public struct CompletionEvent: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var reminderID: UUID
    public var occurredAt: Date
    public var milliliters: Int?

    public init(id: UUID = UUID(), reminderID: UUID, occurredAt: Date, milliliters: Int? = nil) {
        self.id = id
        self.reminderID = reminderID
        self.occurredAt = occurredAt
        self.milliliters = milliliters
    }
}

/// Versioned on-disk document. Only state and events live here, never derived caches.
public struct DeskDocument: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var reminders: [Reminder]
    public var dailyGoalML: Int
    public var language: AppLanguage
    public var completionEvents: [CompletionEvent]

    public init(version: Int = DeskDocument.currentVersion, reminders: [Reminder], dailyGoalML: Int = 2000, language: AppLanguage = .zhHans, completionEvents: [CompletionEvent] = []) {
        self.version = version
        self.reminders = reminders
        self.dailyGoalML = dailyGoalML
        self.language = language
        self.completionEvents = completionEvents
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        reminders = try container.decode([Reminder].self, forKey: .reminders)
        dailyGoalML = try container.decode(Int.self, forKey: .dailyGoalML)
        language = try container.decode(AppLanguage.self, forKey: .language)
        completionEvents = try container.decodeIfPresent([CompletionEvent].self, forKey: .completionEvents) ?? []
    }
}

/// Storage seam. Implementations persist the whole document atomically.
public protocol DocumentStore {
    /// Returns nil when no document exists yet.
    func load() throws -> DeskDocument?
    func save(_ document: DeskDocument) throws
}

/// The user's answer to "how much did you drink?" for a water-recording reminder.
public enum WaterInput: Equatable, Sendable {
    /// The default "喝了一杯" amount: 250 ml.
    case cup
    /// Free-form user input; must be a positive whole number of milliliters.
    case custom(String)
}

/// Why an action was refused. A refused action changes no state.
public enum ActionRejection: Equatable, Sendable {
    case reminderNotFound
    case invalidWaterAmount
    case snoozeRequiresDue
    case invalidName
    case invalidMessage
    case invalidInterval
}

/// New interval supplied when editing a reminder. `.unchanged` leaves both the interval and the countdown alone.
public enum IntervalInput: Equatable, Sendable {
    case unchanged
    case minutes(Int)
    case custom(String)
}

/// Why a notification should be delivered. Delivery is the app shell's job.
public enum NotificationKind: Equatable, Sendable {
    case reminderDue
}

/// A notification the engine wants sent after an action or evaluation.
public struct NotificationIntent: Equatable, Sendable {
    public var kind: NotificationKind
    public var reminderID: UUID?
    public var title: String
    public var message: String
}

/// Result of an action or evaluation: any refusal plus the notifications newly produced.
public struct ActionOutcome: Equatable, Sendable {
    public var rejection: ActionRejection?
    public var intents: [NotificationIntent]
    /// Set only by `addReminder` when the reminder was created.
    public var createdReminderID: UUID?

    public init(rejection: ActionRejection? = nil, intents: [NotificationIntent] = [], createdReminderID: UUID? = nil) {
        self.rejection = rejection
        self.intents = intents
        self.createdReminderID = createdReminderID
    }
}

/// Read model rendered by the app shell.
public struct ReminderSnapshot: Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var message: String
    public var intervalMinutes: Int
    public var recordsWater: Bool
    public var isPaused: Bool
    public var isDue: Bool
    public var remainingSeconds: Int
}

public struct DeskSnapshot: Equatable, Sendable {
    public var reminders: [ReminderSnapshot]
    public var dailyGoalML: Int
    public var language: AppLanguage
    public var completionEvents: [CompletionEvent]
}

public enum DeskEngineError: Error, Equatable {
    case unsupportedDocumentVersion(Int)
}

/// Pure domain facade: actions in, read-model snapshot and notification intents out.
/// No AppKit, no timers, no real clock reads.
public final class DeskEngine {
    public static let defaultCupMilliliters = 250
    public static let snoozeDuration: TimeInterval = 5 * 60

    private let clock: Clock
    private let calendar: Calendar
    private let store: DocumentStore
    private var document: DeskDocument

    public init(clock: Clock, calendar: Calendar, store: DocumentStore) throws {
        self.clock = clock
        self.calendar = calendar
        self.store = store
        if let loaded = try store.load() {
            guard loaded.version == DeskDocument.currentVersion else {
                throw DeskEngineError.unsupportedDocumentVersion(loaded.version)
            }
            self.document = loaded
        } else {
            let seeded = DeskEngine.seedDocument(now: clock.now)
            self.document = seeded
            try store.save(seeded)
        }
    }

    /// First-run defaults: 喝水 30 min (records water), 休息眼睛 45 min (no water), goal 2000ml, Simplified Chinese.
    static func seedDocument(now: Date) -> DeskDocument {
        DeskDocument(
            reminders: [
                Reminder(name: "喝水", message: "该喝水了", intervalMinutes: 30, recordsWater: true, nextDueAt: now.addingTimeInterval(30 * 60)),
                Reminder(name: "休息眼睛", message: "让眼睛休息一下", intervalMinutes: 45, recordsWater: false, nextDueAt: now.addingTimeInterval(45 * 60))
            ],
            dailyGoalML: 2000,
            language: .zhHans
        )
    }

    // MARK: - Actions

    /// Check the wall clock: nudge due reminders once per cycle boundary and never store a missed backlog.
    @discardableResult
    public func evaluate() -> ActionOutcome {
        let now = clock.now
        var intents: [NotificationIntent] = []
        var changed = false
        for index in document.reminders.indices {
            var reminder = document.reminders[index]
            guard !reminder.isPaused else { continue }
            let interval = TimeInterval(reminder.intervalMinutes * 60)
            // Skip past cycle boundaries that already elapsed, so at most one nudge is produced now.
            while now >= reminder.nextDueAt.addingTimeInterval(interval) {
                reminder.nextDueAt = reminder.nextDueAt.addingTimeInterval(interval)
                reminder.announcedDueAt = nil
                changed = true
            }
            if now >= reminder.nextDueAt, reminder.announcedDueAt != reminder.nextDueAt {
                reminder.announcedDueAt = reminder.nextDueAt
                intents.append(NotificationIntent(kind: .reminderDue, reminderID: reminder.id, title: reminder.name, message: reminder.message))
                changed = true
            }
            document.reminders[index] = reminder
        }
        if changed {
            persist()
        }
        return ActionOutcome(rejection: nil, intents: intents)
    }

    /// Complete a reminder: record an event at the current time and schedule the next nudge one interval later.
    @discardableResult
    public func complete(reminderID: UUID, waterInput: WaterInput = .cup) -> ActionOutcome {
        guard let index = document.reminders.firstIndex(where: { $0.id == reminderID }) else {
            return ActionOutcome(rejection: .reminderNotFound)
        }
        let reminder = document.reminders[index]
        var milliliters: Int?
        if reminder.recordsWater {
            switch waterInput {
            case .cup:
                milliliters = DeskEngine.defaultCupMilliliters
            case .custom(let raw):
                guard let parsed = DeskEngine.parsePositiveWholeNumber(raw) else {
                    return ActionOutcome(rejection: .invalidWaterAmount)
                }
                milliliters = parsed
            }
        }
        let now = clock.now
        document.completionEvents.append(CompletionEvent(reminderID: reminderID, occurredAt: now, milliliters: milliliters))
        let interval = TimeInterval(reminder.intervalMinutes * 60)
        document.reminders[index].nextDueAt = now.addingTimeInterval(interval)
        document.reminders[index].announcedDueAt = nil
        persist()
        return ActionOutcome(rejection: nil)
    }

    /// Snooze a reminder that is due right now: defer exactly five minutes without recording an event or changing config.
    @discardableResult
    public func snooze(reminderID: UUID) -> ActionOutcome {
        guard let index = document.reminders.firstIndex(where: { $0.id == reminderID }) else {
            return ActionOutcome(rejection: .reminderNotFound)
        }
        let now = clock.now
        guard now >= document.reminders[index].nextDueAt else {
            return ActionOutcome(rejection: .snoozeRequiresDue)
        }
        document.reminders[index].nextDueAt = now.addingTimeInterval(DeskEngine.snoozeDuration)
        document.reminders[index].announcedDueAt = nil
        persist()
        return ActionOutcome(rejection: nil)
    }

    // MARK: - Pause and resume

    /// Pause a reminder: it stays silent until explicitly resumed; pause always wins over a pending snooze.
    @discardableResult
    public func pause(reminderID: UUID) -> ActionOutcome {
        guard let index = document.reminders.firstIndex(where: { $0.id == reminderID }) else {
            return ActionOutcome(rejection: .reminderNotFound)
        }
        document.reminders[index].isPaused = true
        persist()
        return ActionOutcome()
    }

    /// Resume a paused reminder: keep its interval, discard any remaining time or snooze, restart a full interval from now.
    /// Resuming a reminder that is already active changes nothing (it does not reset its countdown).
    @discardableResult
    public func resume(reminderID: UUID) -> ActionOutcome {
        guard let index = document.reminders.firstIndex(where: { $0.id == reminderID }) else {
            return ActionOutcome(rejection: .reminderNotFound)
        }
        guard document.reminders[index].isPaused else {
            return ActionOutcome()
        }
        let now = clock.now
        document.reminders[index].isPaused = false
        document.reminders[index].nextDueAt = now.addingTimeInterval(TimeInterval(document.reminders[index].intervalMinutes * 60))
        document.reminders[index].announcedDueAt = nil
        persist()
        return ActionOutcome()
    }

    // MARK: - Management

    /// Create a reminder. A new reminder defaults to not recording water; it is active and counts a full interval from now.
    @discardableResult
    public func addReminder(name: String, message: String, intervalMinutes: Int, recordsWater: Bool = false) -> ActionOutcome {
        guard let cleanName = DeskEngine.nonBlank(name) else { return ActionOutcome(rejection: .invalidName) }
        guard let cleanMessage = DeskEngine.nonBlank(message) else { return ActionOutcome(rejection: .invalidMessage) }
        guard DeskEngine.isValidInterval(intervalMinutes) else { return ActionOutcome(rejection: .invalidInterval) }
        let now = clock.now
        let reminder = Reminder(
            name: cleanName,
            message: cleanMessage,
            intervalMinutes: intervalMinutes,
            recordsWater: recordsWater,
            isPaused: false,
            nextDueAt: now.addingTimeInterval(TimeInterval(intervalMinutes * 60)),
            announcedDueAt: nil
        )
        document.reminders.append(reminder)
        persist()
        return ActionOutcome(createdReminderID: reminder.id)
    }

    /// Edit a reminder. Changing the interval restarts its countdown from now with the new interval;
    /// editing name, message or the water-recording flag leaves the countdown untouched.
    /// A changed interval also clears any pending announcement so the fresh countdown is judged afresh.
    @discardableResult
    public func updateReminder(reminderID: UUID, name: String, message: String, intervalInput: IntervalInput, recordsWater: Bool) -> ActionOutcome {
        guard let index = document.reminders.firstIndex(where: { $0.id == reminderID }) else {
            return ActionOutcome(rejection: .reminderNotFound)
        }
        guard let cleanName = DeskEngine.nonBlank(name) else { return ActionOutcome(rejection: .invalidName) }
        guard let cleanMessage = DeskEngine.nonBlank(message) else { return ActionOutcome(rejection: .invalidMessage) }

        var newIntervalMinutes: Int?
        switch intervalInput {
        case .unchanged:
            newIntervalMinutes = nil
        case .minutes(let minutes):
            guard DeskEngine.isValidInterval(minutes) else { return ActionOutcome(rejection: .invalidInterval) }
            if minutes != document.reminders[index].intervalMinutes {
                newIntervalMinutes = minutes
            }
        case .custom(let raw):
            guard let minutes = DeskEngine.parsePositiveWholeNumber(raw) else { return ActionOutcome(rejection: .invalidInterval) }
            guard DeskEngine.isValidInterval(minutes) else { return ActionOutcome(rejection: .invalidInterval) }
            if minutes != document.reminders[index].intervalMinutes {
                newIntervalMinutes = minutes
            }
        }

        document.reminders[index].name = cleanName
        document.reminders[index].message = cleanMessage
        document.reminders[index].recordsWater = recordsWater
        if let newIntervalMinutes {
            let now = clock.now
            document.reminders[index].intervalMinutes = newIntervalMinutes
            document.reminders[index].nextDueAt = now.addingTimeInterval(TimeInterval(newIntervalMinutes * 60))
            document.reminders[index].announcedDueAt = nil
        }
        persist()
        return ActionOutcome()
    }

    /// Delete a reminder: it disappears and stops nudging; its past completion events are kept forever.
    @discardableResult
    public func deleteReminder(reminderID: UUID) -> ActionOutcome {
        guard let index = document.reminders.firstIndex(where: { $0.id == reminderID }) else {
            return ActionOutcome(rejection: .reminderNotFound)
        }
        document.reminders.remove(at: index)
        persist()
        return ActionOutcome()
    }

    // MARK: - Read model

    public func snapshot() -> DeskSnapshot {
        let now = clock.now
        let reminders = document.reminders.map { reminder in
            ReminderSnapshot(
                id: reminder.id,
                name: reminder.name,
                message: reminder.message,
                intervalMinutes: reminder.intervalMinutes,
                recordsWater: reminder.recordsWater,
                isPaused: reminder.isPaused,
                isDue: !reminder.isPaused && now >= reminder.nextDueAt,
                remainingSeconds: max(0, Int(reminder.nextDueAt.timeIntervalSince(now).rounded(.up)))
            )
        }
        return DeskSnapshot(reminders: reminders, dailyGoalML: document.dailyGoalML, language: document.language, completionEvents: document.completionEvents)
    }

    // MARK: - Helpers

    private func persist() {
        try? store.save(document)
    }

    /// Accepts only a positive whole number written with ASCII digits (surrounding whitespace allowed).
    static func parsePositiveWholeNumber(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 9, trimmed.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        guard let value = Int(trimmed), value > 0 else { return nil }
        return value
    }

    /// Reminder intervals are positive whole minutes and a multiple of five.
    static func isValidInterval(_ minutes: Int) -> Bool {
        minutes > 0 && minutes % 5 == 0
    }

    /// Parses free-form interval text: only a positive whole number of minutes that is a multiple of five is accepted.
    public static func parseIntervalMinutes(_ raw: String) -> Int? {
        guard let minutes = parsePositiveWholeNumber(raw), isValidInterval(minutes) else { return nil }
        return minutes
    }

    static func nonBlank(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
