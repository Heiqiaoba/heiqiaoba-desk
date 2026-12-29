import Testing
import Foundation
@testable import DeskCore

@Suite("Pause, resume and reminder management")
struct ReminderManagementTests {
    private static let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeEngine(now: Date = start) throws -> (DeskEngine, FakeClock, MemoryDocumentStore) {
        let clock = FakeClock(now)
        let store = MemoryDocumentStore()
        let engine = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)
        return (engine, clock, store)
    }

    private func id(named name: String, in engine: DeskEngine) throws -> UUID {
        try #require(engine.snapshot().reminders.first { $0.name == name }).id
    }

    /// Intents concerning only one reminder (other reminders keep their own schedule).
    private func intents(for reminderID: UUID, in outcome: ActionOutcome) -> [NotificationIntent] {
        outcome.intents.filter { $0.reminderID == reminderID }
    }

    // MARK: - Pause and resume

    @Test("Pausing one reminder silences it across many cycles while others still nudge")
    func pauseSilencesOnlyThatReminder() throws {
        let (engine, clock, _) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)
        let eyesID = try id(named: "休息眼睛", in: engine)

        clock.advance(seconds: 300)
        let paused = engine.pause(reminderID: waterID)
        #expect(paused.rejection == nil)
        #expect(paused.intents.isEmpty)
        #expect(engine.snapshot().reminders.first { $0.id == waterID }?.isPaused == true)

        // 120 minutes pass with regular evaluation: water never nudges; eyes nudges at each 45-min boundary.
        var waterIntents = 0
        var eyesIntents = 0
        for _ in 0..<240 {
            clock.advance(seconds: 30)
            for intent in engine.evaluate().intents {
                if intent.reminderID == waterID { waterIntents += 1 }
                if intent.reminderID == eyesID { eyesIntents += 1 }
            }
        }
        #expect(waterIntents == 0)
        #expect(eyesIntents >= 2)
        #expect(engine.snapshot().completionEvents.isEmpty)
    }

    @Test("Resuming keeps the original interval and restarts the full countdown from resume time")
    func resumeRestartsFullInterval() throws {
        let (engine, clock, store) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)

        clock.advance(seconds: 600) // 10:00 consumed, 20:00 left
        engine.pause(reminderID: waterID)
        clock.advance(seconds: 5000) // paused for a long time, well past the original 30:00 due
        #expect(intents(for: waterID, in: engine.evaluate()).isEmpty)
        #expect(engine.snapshot().reminders.first { $0.id == waterID }?.isDue == false)

        let resumedAt = clock.now
        let outcome = engine.resume(reminderID: waterID)
        #expect(outcome.rejection == nil)
        #expect(outcome.intents.isEmpty)

        let resumed = try #require(engine.snapshot().reminders.first { $0.id == waterID })
        #expect(resumed.isPaused == false)
        #expect(resumed.intervalMinutes == 30)
        #expect(resumed.remainingSeconds == 1800) // full interval, not the pre-pause 20:00
        #expect(resumed.isDue == false)

        // Same state and timestamp after restart.
        let restarted = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)
        #expect(intents(for: waterID, in: restarted.evaluate()).isEmpty)
        let restored = try #require(restarted.snapshot().reminders.first { $0.id == waterID })
        #expect(restored.isPaused == false)
        #expect(restored.remainingSeconds == 1800)

        clock.advance(seconds: 1799)
        #expect(intents(for: waterID, in: restarted.evaluate()).isEmpty)
        clock.advance(seconds: 1)
        let due = intents(for: waterID, in: restarted.evaluate())
        #expect(due.map(\.reminderID) == [waterID])
        #expect(restarted.snapshot().reminders.first { $0.id == waterID }?.isDue == true)
        _ = resumedAt
    }

    @Test("Pause state survives restart and local midnight")
    func pauseSurvivesRestartAndMidnight() throws {
        let (engine, clock, store) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)

        engine.pause(reminderID: waterID)
        clock.advance(seconds: 24 * 3600) // crosses local midnight and many cycles
        #expect(intents(for: waterID, in: engine.evaluate()).isEmpty)
        #expect(engine.snapshot().reminders.first { $0.id == waterID }?.isPaused == true)

        let restarted = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)
        let after = restarted.snapshot().reminders.first { $0.id == waterID }
        #expect(after?.isPaused == true)
        #expect(after?.isDue == false)
        #expect(intents(for: waterID, in: restarted.evaluate()).isEmpty)
        let eyesPaused = restarted.snapshot().reminders.first { $0.name == "休息眼睛" }?.isPaused
        #expect(eyesPaused == false)
    }

    private func eyesID(in engine: DeskEngine) throws -> UUID { try id(named: "休息眼睛", in: engine) }

    @Test("Pausing during snooze wins; resuming restarts the original interval rather than the snooze")
    func pauseDuringSnooze() throws {
        let (engine, clock, _) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)

        clock.advance(seconds: 1800)
        _ = engine.evaluate()
        #expect(engine.snooze(reminderID: waterID).rejection == nil)
        clock.advance(seconds: 120) // 2 of the 5 snooze minutes elapsed

        #expect(engine.pause(reminderID: waterID).rejection == nil)
        #expect(engine.snapshot().reminders.first { $0.id == waterID }?.remainingSeconds == 180)

        for _ in 0..<20 { // ten minutes: past the snooze expiry
            clock.advance(seconds: 30)
            #expect(intents(for: waterID, in: engine.evaluate()).isEmpty)
        }

        #expect(engine.resume(reminderID: waterID).rejection == nil)
        let resumed = try #require(engine.snapshot().reminders.first { $0.id == waterID })
        #expect(resumed.remainingSeconds == 1800)
        #expect(resumed.intervalMinutes == 30)
        // No stale snooze fires earlier.
        clock.advance(seconds: 1799)
        #expect(intents(for: waterID, in: engine.evaluate()).isEmpty)
        clock.advance(seconds: 1)
        #expect(intents(for: waterID, in: engine.evaluate()).map(\.reminderID) == [waterID])
    }

    @Test("Pause/resume reject unknown ids and resume is a no-op for an active reminder")
    func pauseResumeEdgeCases() throws {
        let (engine, clock, _) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)

        #expect(engine.pause(reminderID: UUID()).rejection == .reminderNotFound)
        #expect(engine.resume(reminderID: UUID()).rejection == .reminderNotFound)
        #expect(engine.pause(reminderID: waterID).rejection == nil)

        clock.advance(seconds: 100)
        // Resuming a reminder that is not paused does not reset its countdown.
        let eyesID = try id(named: "休息眼睛", in: engine)
        let resumeActive = engine.resume(reminderID: eyesID)
        #expect(resumeActive.rejection == nil)
        #expect(engine.snapshot().reminders.first { $0.name == "休息眼睛" }?.remainingSeconds == 2600)
    }

    // MARK: - Interval validation

    @Test("Valid interval custom values are positive multiples of five; invalid ones are refused")
    func intervalValidation() throws {
        let (engine, clock, _) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)

        clock.advance(seconds: 60)
        for good in ["5", "15", "20", " 25 ", "60", "120"] {
            let outcome = engine.updateReminder(reminderID: waterID, name: "喝水", message: "该喝水了", intervalInput: .custom(good), recordsWater: true)
            #expect(outcome.rejection == nil, "interval \(good.debugDescription)")
        }
        // After the last valid update to 120, the countdown restarted from that moment.
        #expect(engine.snapshot().reminders.first { $0.id == waterID }?.intervalMinutes == 120)

        let before = engine.snapshot().reminders.first { $0.id == waterID }
        for bad in ["0", "-10", "12", "1.5", "abc", "", "  ", "30min", "+30"] {
            let outcome = engine.updateReminder(reminderID: waterID, name: "改名尝试", message: "文案尝试", intervalInput: .custom(bad), recordsWater: false)
            #expect(outcome.rejection == .invalidInterval, "interval \(bad.debugDescription)")
        }
        let after = engine.snapshot().reminders.first { $0.id == waterID }
        #expect(after == before) // refused edits changed nothing at all
    }

    // MARK: - Create

    @Test("Creating a reminder defaults to not recording water and starts a full interval")
    func createReminder() throws {
        let (engine, clock, store) = try makeEngine()
        clock.advance(seconds: 120)

        let outcome = engine.addReminder(name: "  伸个懒腰  ", message: "  站起来活动一下  ", intervalMinutes: 15, recordsWater: false)
        let createdID = try #require(outcome.createdReminderID)
        #expect(outcome.rejection == nil)
        let snapshot = engine.snapshot()
        #expect(snapshot.reminders.count == 3)
        let created = try #require(snapshot.reminders.first { $0.id == createdID })
        #expect(created.name == "伸个懒腰")
        #expect(created.message == "站起来活动一下")
        #expect(created.intervalMinutes == 15)
        #expect(created.recordsWater == false)
        #expect(created.isPaused == false)
        #expect(created.isDue == false)
        #expect(created.remainingSeconds == 900)

        // Default flag: omit recordsWater -> false.
        let second = engine.addReminder(name: "倒水", message: "顺便走走", intervalMinutes: 30)
        let secondID = try #require(second.createdReminderID)
        #expect(engine.snapshot().reminders.first { $0.id == secondID }?.recordsWater == false)

        // Optimistic-UI contract: the existing DeskCore(clock:calendar:store:) init reloads the persisted new reminder.
        let restarted = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)
        #expect(restarted.snapshot().reminders.count == 4)
        #expect(restarted.snapshot().reminders.first { $0.id == createdID }?.name == "伸个懒腰")
    }

    @Test("Adding rejects blank names or messages and invalid intervals without changing anything")
    func createRejectsInvalidInput() throws {
        let (engine, _, _) = try makeEngine()
        let before = engine.snapshot()

        #expect(engine.addReminder(name: "   ", message: "文案", intervalMinutes: 15).rejection == .invalidName)
        #expect(engine.addReminder(name: "名称", message: "  ", intervalMinutes: 15).rejection == .invalidMessage)
        for bad in [0, -5, 7, 12, 1] {
            #expect(engine.addReminder(name: "名称", message: "文案", intervalMinutes: bad).rejection == .invalidInterval, "\(bad)")
        }
        #expect(engine.snapshot() == before)
    }

    // MARK: - Edit

    @Test("Editing name, message or water flag keeps the countdown; editing interval restarts it")
    func editKeepsOrRestartsTimingCorrectly() throws {
        let (engine, clock, store) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)

        clock.advance(seconds: 600) // 20:00 left of 30:00
        let renamed = engine.updateReminder(reminderID: waterID, name: "多喝水", message: "来一杯水", intervalInput: .unchanged, recordsWater: true)
        #expect(renamed.rejection == nil)
        var snapshot = engine.snapshot()
        var water = try #require(snapshot.reminders.first { $0.id == waterID })
        #expect(water.name == "多喝水")
        #expect(water.message == "来一杯水")
        #expect(water.remainingSeconds == 1200) // untouched
        #expect(water.intervalMinutes == 30)

        clock.advance(seconds: 60) // 20:00 left at 11:00
        let changedInterval = engine.updateReminder(reminderID: waterID, name: "多喝水", message: "来一杯水", intervalInput: .minutes(45), recordsWater: true)
        #expect(changedInterval.rejection == nil)
        snapshot = engine.snapshot()
        water = try #require(snapshot.reminders.first { $0.id == waterID })
        #expect(water.intervalMinutes == 45)
        #expect(water.remainingSeconds == 2700) // restarted from 11:00 with the new interval

        clock.advance(seconds: 600) // 21:00
        let toggledOff = engine.updateReminder(reminderID: waterID, name: "多喝水", message: "来一杯水", intervalInput: .unchanged, recordsWater: false)
        #expect(toggledOff.rejection == nil)
        snapshot = engine.snapshot()
        water = try #require(snapshot.reminders.first { $0.id == waterID })
        #expect(water.recordsWater == false)
        #expect(water.remainingSeconds == 2100) // 36:00 left of 45:00; no reset from the flag change

        // Flag drives event shape: now a completion carries no milliliters.
        clock.advance(seconds: 2100) // due at 56:00
        #expect(intents(for: waterID, in: engine.evaluate()).map(\.reminderID) == [waterID])
        let completed = engine.complete(reminderID: waterID)
        #expect(completed.rejection == nil)
        #expect(engine.snapshot().completionEvents.last?.reminderID == waterID)
        #expect(engine.snapshot().completionEvents.last?.milliliters == nil)

        // Toggle back on: next completion does record water.
        let backOn = engine.updateReminder(reminderID: waterID, name: "多喝水", message: "来一杯水", intervalInput: .unchanged, recordsWater: true)
        #expect(backOn.rejection == nil)
        _ = engine.complete(reminderID: waterID)
        #expect(engine.snapshot().completionEvents.last?.milliliters == 250)

        let restarted = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)
        #expect(restarted.snapshot().reminders.first { $0.id == waterID }?.name == "多喝水")
        #expect(restarted.snapshot().reminders.first { $0.id == waterID }?.recordsWater == true)
    }

    @Test("Same-interval explicit update does not restart the countdown; editing rejects invalid values and unknown ids")
    func editSubtleties() throws {
        let (engine, clock, _) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)

        clock.advance(seconds: 300) // 25:00 left
        let same = engine.updateReminder(reminderID: waterID, name: "喝水", message: "该喝水了", intervalInput: .minutes(30), recordsWater: true)
        #expect(same.rejection == nil)
        #expect(engine.snapshot().reminders.first { $0.id == waterID }?.remainingSeconds == 1500)

        #expect(engine.updateReminder(reminderID: UUID(), name: "x", message: "y", intervalInput: .unchanged, recordsWater: false).rejection == .reminderNotFound)
        #expect(engine.updateReminder(reminderID: waterID, name: "  ", message: "y", intervalInput: .unchanged, recordsWater: true).rejection == .invalidName)
        #expect(engine.updateReminder(reminderID: waterID, name: "x", message: "", intervalInput: .unchanged, recordsWater: true).rejection == .invalidMessage)
        #expect(engine.snapshot().reminders.first { $0.id == waterID }?.name == "喝水")
    }

    @Test("A dismissed due reminder gets a fresh pending boundary when its interval is edited")
    func editIntervalClearsPendingAnnouncement() throws {
        let (engine, clock, _) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)

        clock.advance(seconds: 1800)
        #expect(engine.evaluate().intents.count == 1) // water announced
        clock.advance(seconds: 30)
        let outcome = engine.updateReminder(reminderID: waterID, name: "喝水", message: "该喝水了", intervalInput: .minutes(15), recordsWater: true)
        #expect(outcome.rejection == nil)
        let water = try #require(engine.snapshot().reminders.first { $0.id == waterID })
        #expect(water.remainingSeconds == 900)
        #expect(water.isDue == false)
        clock.advance(seconds: 900)
        #expect(intents(for: waterID, in: engine.evaluate()).map(\.reminderID) == [waterID])
    }

    // MARK: - Delete

    @Test("Deleting removes the reminder from the list and nudges but keeps history intact")
    func deleteKeepsHistory() throws {
        let (engine, clock, store) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)
        let eyesID = try id(named: "休息眼睛", in: engine)

        clock.advance(seconds: 1800)
        engine.complete(reminderID: waterID)
        #expect(engine.snapshot().completionEvents.count == 1)

        let deleted = engine.deleteReminder(reminderID: waterID)
        #expect(deleted.rejection == nil)
        #expect(deleted.intents.isEmpty)
        var snapshot = engine.snapshot()
        #expect(snapshot.reminders.map(\.id) == [eyesID])
        #expect(snapshot.completionEvents.count == 1) // history survives
        #expect(snapshot.completionEvents.first?.reminderID == waterID)
        #expect(snapshot.completionEvents.first?.milliliters == 250)

        for _ in 0..<240 { // two hours
            clock.advance(seconds: 30)
            #expect(engine.evaluate().intents.contains { $0.reminderID == waterID } == false)
        }
        #expect(engine.snapshot().reminders.map(\.id) == [eyesID])
        #expect(engine.snapshot().completionEvents.count == 1)

        #expect(engine.complete(reminderID: waterID).rejection == .reminderNotFound)
        #expect(engine.snooze(reminderID: waterID).rejection == .reminderNotFound)
        #expect(engine.pause(reminderID: waterID).rejection == .reminderNotFound)
        #expect(engine.deleteReminder(reminderID: waterID).rejection == .reminderNotFound)

        // Preset can also be deleted; deletion persists across restart.
        #expect(engine.deleteReminder(reminderID: eyesID).rejection == nil)
        snapshot = engine.snapshot()
        #expect(snapshot.reminders.isEmpty)
        #expect(snapshot.completionEvents.count == 1)

        let restarted = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)
        #expect(restarted.snapshot().reminders.isEmpty) // no re-seeding of presets
        #expect(restarted.snapshot().completionEvents.count == 1)
        #expect(restarted.evaluate().intents.isEmpty)
    }

    // MARK: - Persistence

    @Test("All management changes persist and restore across a fresh engine")
    func managementPersists() throws {
        let (engine, clock, store) = try makeEngine()
        let eyesID = try id(named: "休息眼睛", in: engine)
        engine.pause(reminderID: eyesID)
        _ = engine.updateReminder(reminderID: eyesID, name: "看远处", message: "望向窗外", intervalInput: .minutes(60), recordsWater: true)
        _ = engine.addReminder(name: "起身", message: "站起来走两步", intervalMinutes: 20)
        let waterID = try id(named: "喝水", in: engine)
        _ = engine.updateReminder(reminderID: waterID, name: "喝水", message: "该喝水了", intervalInput: .unchanged, recordsWater: true)

        let restarted = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)
        let snapshot = restarted.snapshot()
        #expect(snapshot.reminders.map(\.name) == ["喝水", "看远处", "起身"])
        let eyes = try #require(snapshot.reminders.first { $0.id == eyesID })
        #expect(eyes.message == "望向窗外")
        #expect(eyes.intervalMinutes == 60)
        #expect(eyes.recordsWater == true)
        #expect(eyes.isPaused == true)
        #expect(eyes.remainingSeconds == 3600)
        let added = try #require(snapshot.reminders.first { $0.name == "起身" })
        #expect(added.intervalMinutes == 20)
        #expect(added.recordsWater == false)
        #expect(added.isPaused == false)
        #expect(added.remainingSeconds == 1200)
    }
}
