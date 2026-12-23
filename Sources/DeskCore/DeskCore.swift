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
    public var nextDueAt: Date

    public init(id: UUID = UUID(), name: String, message: String, intervalMinutes: Int, recordsWater: Bool, isPaused: Bool = false, nextDueAt: Date) {
        self.id = id
        self.name = name
        self.message = message
        self.intervalMinutes = intervalMinutes
        self.recordsWater = recordsWater
        self.isPaused = isPaused
        self.nextDueAt = nextDueAt
    }
}

/// Versioned on-disk document. Only state and events live here, never derived caches.
public struct DeskDocument: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var reminders: [Reminder]
    public var dailyGoalML: Int
    public var language: AppLanguage

    public init(version: Int = DeskDocument.currentVersion, reminders: [Reminder], dailyGoalML: Int = 2000, language: AppLanguage = .zhHans) {
        self.version = version
        self.reminders = reminders
        self.dailyGoalML = dailyGoalML
        self.language = language
    }
}

/// Storage seam. Implementations persist the whole document atomically.
public protocol DocumentStore {
    /// Returns nil when no document exists yet.
    func load() throws -> DeskDocument?
    func save(_ document: DeskDocument) throws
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
}

public enum DeskEngineError: Error, Equatable {
    case unsupportedDocumentVersion(Int)
}

/// Pure domain facade: actions in, read-model snapshot out. No AppKit, no timers, no real clock reads.
public final class DeskEngine {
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
                isDue: now >= reminder.nextDueAt,
                remainingSeconds: max(0, Int(reminder.nextDueAt.timeIntervalSince(now).rounded(.up)))
            )
        }
        return DeskSnapshot(reminders: reminders, dailyGoalML: document.dailyGoalML, language: document.language)
    }
}
