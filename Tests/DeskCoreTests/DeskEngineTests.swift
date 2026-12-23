import Testing
import Foundation
@testable import DeskCore

@Suite("DeskEngine")
struct DeskEngineTests {
    @Test("First launch seeds two preset reminders with defaults")
    func firstLaunchSeedsPresets() throws {
        let clock = FakeClock(Date(timeIntervalSince1970: 1_800_000_000))
        let store = MemoryDocumentStore()
        let engine = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)

        let snapshot = engine.snapshot()

        #expect(snapshot.reminders.map(\.name) == ["喝水", "休息眼睛"])
        #expect(snapshot.reminders.map(\.message) == ["该喝水了", "让眼睛休息一下"])
        #expect(snapshot.reminders.map(\.intervalMinutes) == [30, 45])
        #expect(snapshot.reminders.map(\.recordsWater) == [true, false])
        #expect(snapshot.reminders.map(\.isPaused) == [false, false])
        #expect(snapshot.reminders.map(\.remainingSeconds) == [1800, 2700])
        #expect(snapshot.dailyGoalML == 2000)
        #expect(snapshot.language == .zhHans)
        #expect(store.savedDocument != nil)
    }

    @Test("Countdown follows the wall clock and clamps at zero")
    func countdownFollowsWallClock() throws {
        let clock = FakeClock(Date(timeIntervalSince1970: 1_800_000_000))
        let engine = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: MemoryDocumentStore())

        clock.advance(seconds: 10)
        #expect(engine.snapshot().reminders.map(\.remainingSeconds) == [1790, 2690])

        clock.advance(seconds: 1790) // 30 minutes after seed: 喝水 is due, 休息眼睛 still 15 min left
        let afterInterval = engine.snapshot().reminders
        #expect(afterInterval.map(\.remainingSeconds) == [0, 900])
        #expect(afterInterval.map(\.isDue) == [true, false])

        clock.advance(seconds: 3600)
        let overdue = engine.snapshot().reminders
        #expect(overdue.map(\.remainingSeconds) == [0, 0])
        #expect(overdue.map(\.isDue) == [true, true])
    }

    @Test("Restart restores the saved plan without reseeding or resetting countdown")
    func restartRestoresSavedPlan() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let clock = FakeClock(start)
        let store = MemoryDocumentStore()
        _ = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)
        let firstIDs = store.savedDocument!.reminders.map(\.id)

        clock.advance(seconds: 601)
        let restarted = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)
        let snapshot = restarted.snapshot()

        #expect(snapshot.reminders.count == 2)
        #expect(snapshot.reminders.map(\.id) == firstIDs)
        #expect(snapshot.reminders.map(\.name) == ["喝水", "休息眼睛"])
        #expect(snapshot.reminders.map(\.remainingSeconds) == [1199, 2099])
        #expect(snapshot.dailyGoalML == 2000)
        #expect(snapshot.language == .zhHans)
        #expect(store.savedDocument!.reminders.map(\.id) == firstIDs)
        #expect(store.savedDocument!.reminders[0].nextDueAt == start.addingTimeInterval(1800))
    }

    @Test("Saved goal, language and reminder config survive restart")
    func savedSettingsSurviveRestart() throws {
        let clock = FakeClock(Date(timeIntervalSince1970: 1_800_000_000))
        let store = MemoryDocumentStore()
        let engine = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)
        var doc = store.savedDocument!
        doc.dailyGoalML = 2500
        doc.language = .en
        doc.reminders[0].name = "多喝水"
        doc.reminders[0].message = "Time for water"
        try store.save(doc)

        let restarted = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)
        let snapshot = restarted.snapshot()

        #expect(snapshot.dailyGoalML == 2500)
        #expect(snapshot.language == .en)
        #expect(snapshot.reminders[0].name == "多喝水")
        #expect(snapshot.reminders[0].message == "Time for water")
    }

    @Test("Unsupported document version is rejected instead of silently reseeding")
    func rejectsUnknownVersion() throws {
        let clock = FakeClock(Date(timeIntervalSince1970: 1_800_000_000))
        let store = MemoryDocumentStore()
        var future = DeskEngine.seedDocument(now: clock.now)
        future.version = 99
        store.savedDocument = future

        #expect(throws: DeskEngineError.unsupportedDocumentVersion(99)) {
            _ = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)
        }
        #expect(store.savedDocument?.version == 99)
    }
}

enum TestCalendar {
    static let shanghai: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }()
}

final class FakeClock: Clock {
    var now: Date
    init(_ now: Date) { self.now = now }
    func advance(seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}

final class MemoryDocumentStore: DocumentStore {
    var savedDocument: DeskDocument?
    var loadError: Error?

    func load() throws -> DeskDocument? {
        if let loadError { throw loadError }
        return savedDocument
    }

    func save(_ document: DeskDocument) throws {
        savedDocument = document
    }
}
