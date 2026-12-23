import Testing
import Foundation
@testable import DeskCore

@Suite("Due, completion and snooze")
struct DueCompletionTests {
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

    // MARK: - Due

    @Test("Reminders are not due before their interval and become due with one notification intent at it")
    func dueAtInterval() throws {
        let (engine, clock, _) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)
        let eyesID = try id(named: "休息眼睛", in: engine)

        clock.advance(seconds: 1799)
        #expect(engine.evaluate().intents.isEmpty)
        #expect(engine.snapshot().reminders.allSatisfy { !$0.isDue })

        clock.advance(seconds: 1) // 30:00
        let outcome = engine.evaluate()
        #expect(outcome.rejection == nil)
        #expect(outcome.intents.count == 1)
        let intent = try #require(outcome.intents.first)
        #expect(intent.kind == .reminderDue)
        #expect(intent.reminderID == waterID)
        #expect(intent.title == "喝水")
        #expect(intent.message == "该喝水了")
        #expect(engine.snapshot().reminders.map(\.isDue) == [true, false])
        #expect(engine.snapshot().completionEvents.isEmpty)
        #expect(engine.evaluate().intents.isEmpty) // already notified; awaiting action, no duplicate

        clock.advance(seconds: 900) // 45:00
        let second = engine.evaluate()
        #expect(second.intents.map(\.reminderID) == [eyesID])
        #expect(second.intents.first?.message == "让眼睛休息一下")
        #expect(engine.snapshot().reminders.map(\.isDue) == [true, true])
    }

    @Test("Ignoring a due reminder records nothing and nudges again at each cycle boundary")
    func ignoringNudgesAgainEachBoundary() throws {
        let (engine, clock, store) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)
        let eyesID = try id(named: "休息眼睛", in: engine)

        clock.advance(seconds: 1800)
        #expect(engine.evaluate().intents.map(\.reminderID) == [waterID])
        #expect(engine.snapshot().completionEvents.isEmpty)

        clock.advance(seconds: 899) // 44:59, before the next boundary
        #expect(engine.evaluate().intents.isEmpty)

        clock.advance(seconds: 1) // 45:00: 休息眼睛 reaches its first boundary
        #expect(engine.evaluate().intents.map(\.reminderID) == [eyesID])

        clock.advance(seconds: 899) // 59:59, before the next boundary
        #expect(engine.evaluate().intents.isEmpty)
        #expect(engine.snapshot().completionEvents.isEmpty)
        #expect(engine.snapshot().reminders.allSatisfy { $0.isDue })

        clock.advance(seconds: 1) // 60:00: the water cycle boundary nudges again
        let again = engine.evaluate()
        #expect(again.intents.map(\.reminderID) == [waterID])
        #expect(engine.snapshot().completionEvents.isEmpty)

        // Awaiting state persisted: restarting at the same instant does not repeat the nudge.
        let restarted = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)
        #expect(restarted.evaluate().intents.isEmpty)
        #expect(restarted.snapshot().reminders.allSatisfy { $0.isDue })

        clock.advance(seconds: 1800) // 90:00: both water and eyes hit a boundary
        let nudges = restarted.evaluate().intents
        #expect(nudges.filter { $0.reminderID == waterID }.count == 1)
        #expect(nudges.filter { $0.reminderID == eyesID }.count == 1)
        #expect(restarted.snapshot().completionEvents.isEmpty)
    }

    // MARK: - Completion

    @Test("喝了一杯 records a 250ml intake at completion time and resets the next due to completion plus interval")
    func completingWaterRecordsIntakeAndResets() throws {
        let (engine, clock, store) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)

        clock.advance(seconds: 1800)
        _ = engine.evaluate()
        clock.advance(seconds: 120) // completion at 32:00
        let doneAt = clock.now

        let outcome = engine.complete(reminderID: waterID)
        #expect(outcome.rejection == nil)
        #expect(outcome.intents.isEmpty)

        let snapshot = engine.snapshot()
        let water = try #require(snapshot.reminders.first { $0.id == waterID })
        #expect(water.isDue == false)
        #expect(water.remainingSeconds == 1800)
        #expect(water.intervalMinutes == 30)
        #expect(snapshot.completionEvents.count == 1)
        let event = try #require(snapshot.completionEvents.first)
        #expect(event.reminderID == waterID)
        #expect(event.occurredAt == doneAt)
        #expect(event.milliliters == 250)

        // Persisted: a fresh engine restores the event and the new plan.
        let restarted = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)
        #expect(restarted.snapshot().completionEvents == snapshot.completionEvents)
        #expect(restarted.snapshot().reminders.first { $0.id == waterID }?.remainingSeconds == 1800)

        // The next reminder arrives one interval after completion (32:00 + 30:00 = 62:00).
        clock.advance(seconds: 1799) // 61:59
        #expect(restarted.evaluate().intents.map(\.reminderID).contains(waterID) == false)
        clock.advance(seconds: 1) // 62:00
        let dueAgain = restarted.evaluate().intents.filter { $0.reminderID == waterID }
        #expect(dueAgain.count == 1)
        #expect(restarted.snapshot().completionEvents.count == 1)
    }

    @Test("Early completion resets from completion time; non-water reminders record no milliliters")
    func earlyCompletionNonWater() throws {
        let (engine, clock, _) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)
        let eyesID = try id(named: "休息眼睛", in: engine)

        clock.advance(seconds: 600) // 10:00, well before the 45 minute interval
        let doneAt = clock.now
        let outcome = engine.complete(reminderID: eyesID)
        #expect(outcome.rejection == nil)

        let snapshot = engine.snapshot()
        let eyes = try #require(snapshot.reminders.first { $0.id == eyesID })
        #expect(eyes.isDue == false)
        #expect(eyes.remainingSeconds == 2700) // 10:00 + 45:00 = 55:00
        #expect(eyes.intervalMinutes == 45)
        let event = try #require(snapshot.completionEvents.first)
        #expect(snapshot.completionEvents.count == 1)
        #expect(event.reminderID == eyesID)
        #expect(event.occurredAt == doneAt)
        #expect(event.milliliters == nil)

        clock.advance(seconds: 1200) // 30:00: only water is due at its original schedule
        let atThirty = engine.evaluate().intents
        #expect(atThirty.map(\.reminderID) == [waterID])
        #expect(engine.snapshot().reminders.first { $0.id == eyesID }?.isDue == false)

        clock.advance(seconds: 1499) // 54:59: the original 45:00 boundary for eyes no longer fires
        #expect(engine.evaluate().intents.isEmpty)
        #expect(engine.snapshot().reminders.first { $0.id == eyesID }?.isDue == false)

        clock.advance(seconds: 1) // 55:00 = completion + 45:00
        #expect(engine.evaluate().intents.map(\.reminderID) == [eyesID])
        #expect(engine.snapshot().reminders.first { $0.id == eyesID }?.isDue == true)
    }

    @Test("Any reminder with the water-recording flag takes one cup or a custom positive integer amount; others record none")
    func waterRecordingFlagDrivesAmountHandling() throws {
        let clock = FakeClock(Self.start)
        let store = MemoryDocumentStore()
        let waterID = UUID()
        let stretchID = UUID()
        store.savedDocument = DeskDocument(reminders: [
            Reminder(id: waterID, name: "多喝水", message: "来一杯", intervalMinutes: 15, recordsWater: true, nextDueAt: Self.start.addingTimeInterval(900)),
            Reminder(id: stretchID, name: "站起来", message: "活动一下", intervalMinutes: 20, recordsWater: false, nextDueAt: Self.start.addingTimeInterval(1200))
        ])
        let engine = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)

        clock.advance(seconds: 900)
        #expect(engine.evaluate().intents.map(\.message) == ["来一杯"])

        let custom = engine.complete(reminderID: waterID, waterInput: .custom("300"))
        #expect(custom.rejection == nil)
        #expect(engine.snapshot().completionEvents.last?.milliliters == 300)
        #expect(engine.snapshot().completionEvents.last?.reminderID == waterID)

        let padded = engine.complete(reminderID: waterID, waterInput: .custom(" 400 "))
        #expect(padded.rejection == nil)
        #expect(engine.snapshot().completionEvents.last?.milliliters == 400)

        engine.complete(reminderID: waterID)
        #expect(engine.snapshot().completionEvents.last?.milliliters == 250)

        clock.advance(seconds: 300) // 20:00: non-water reminder is due too
        engine.complete(reminderID: stretchID)
        #expect(engine.snapshot().completionEvents.last?.reminderID == stretchID)
        #expect(engine.snapshot().completionEvents.last?.milliliters == nil)
        #expect(engine.snapshot().completionEvents.filter { $0.milliliters != nil }.count == 3)
    }

    @Test("Invalid custom amounts are rejected with a clear rejection, no event and no timer reset")
    func invalidAmountsRejected() throws {
        let (engine, clock, _) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)

        clock.advance(seconds: 300)
        #expect(engine.complete(reminderID: waterID, waterInput: .custom("0")).rejection == .invalidWaterAmount)
        #expect(engine.snapshot().reminders.first { $0.id == waterID }?.remainingSeconds == 1500)
        #expect(engine.snapshot().completionEvents.isEmpty)

        for bad in ["0", "-5", "1.5", "abc", "", "   ", "250ml", "+300", "٣٠٠"] {
            let outcome = engine.complete(reminderID: waterID, waterInput: .custom(bad))
            #expect(outcome.rejection == .invalidWaterAmount, "input \(bad.debugDescription)")
            #expect(outcome.intents.isEmpty)
            #expect(engine.snapshot().completionEvents.isEmpty)
            #expect(engine.snapshot().reminders.first { $0.id == waterID }?.remainingSeconds == 1500)
            #expect(engine.snapshot().reminders.first { $0.id == waterID }?.isDue == false)
        }

        // Also rejected while due and awaiting: stays due, no event, no reset.
        clock.advance(seconds: 1500) // 30:00
        _ = engine.evaluate()
        clock.advance(seconds: 30)
        #expect(engine.complete(reminderID: waterID, waterInput: .custom("0")).rejection == .invalidWaterAmount)
        #expect(engine.snapshot().reminders.first { $0.id == waterID }?.isDue == true)
        #expect(engine.snapshot().completionEvents.isEmpty)
    }

    // MARK: - Snooze

    @Test("Snoozing a due reminder defers it exactly five minutes without an event or a config change")
    func snoozeDefersFiveMinutes() throws {
        let (engine, clock, _) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)

        clock.advance(seconds: 1800)
        _ = engine.evaluate()
        clock.advance(seconds: 30) // due and awaiting at 30:30

        let outcome = engine.snooze(reminderID: waterID)
        #expect(outcome.rejection == nil)
        #expect(outcome.intents.isEmpty)
        #expect(engine.snapshot().completionEvents.isEmpty)

        let snoozed = try #require(engine.snapshot().reminders.first { $0.id == waterID })
        #expect(snoozed.remainingSeconds == 300)
        #expect(snoozed.isDue == false)
        #expect(snoozed.intervalMinutes == 30)
        #expect(snoozed.name == "喝水")
        #expect(snoozed.message == "该喝水了")
        #expect(snoozed.recordsWater == true)

        clock.advance(seconds: 299)
        #expect(engine.evaluate().intents.isEmpty)
        #expect(engine.snapshot().reminders.first { $0.id == waterID }?.isDue == false)

        clock.advance(seconds: 1) // 35:30, snooze expires
        let again = engine.evaluate()
        #expect(again.intents.map(\.reminderID) == [waterID])
        #expect(again.intents.first?.message == "该喝水了")
        #expect(engine.snapshot().reminders.first { $0.id == waterID }?.isDue == true)
        #expect(engine.snapshot().completionEvents.isEmpty)

        // After a snooze expiry, completing uses the original interval again.
        clock.advance(seconds: 60)
        engine.complete(reminderID: waterID)
        let completed = try #require(engine.snapshot().reminders.first { $0.id == waterID })
        #expect(completed.remainingSeconds == 1800)
        #expect(completed.intervalMinutes == 30)
        #expect(engine.snapshot().completionEvents.last?.milliliters == 250)
    }

    @Test("Only a due, pending reminder can be snoozed")
    func snoozeRequiresDue() throws {
        let (engine, clock, _) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)

        clock.advance(seconds: 600)
        let early = engine.snooze(reminderID: waterID)
        #expect(early.rejection == .snoozeRequiresDue)
        #expect(early.intents.isEmpty)
        #expect(engine.snapshot().reminders.first { $0.id == waterID }?.remainingSeconds == 1200)
        #expect(engine.snapshot().completionEvents.isEmpty)

        #expect(engine.snooze(reminderID: UUID()).rejection == .reminderNotFound)

        // Not due again after completion.
        engine.complete(reminderID: waterID) // at 10:00, next due 40:00
        #expect(engine.snapshot().reminders.first { $0.id == waterID }?.remainingSeconds == 1800)
        #expect(engine.snooze(reminderID: waterID).rejection == .snoozeRequiresDue)
        #expect(engine.snapshot().reminders.first { $0.id == waterID }?.remainingSeconds == 1800)
    }

    // MARK: - Restart

    @Test("Due, snoozed and completed states all survive a restart")
    func statesSurviveRestart() throws {
        let (engine, clock, store) = try makeEngine()
        let waterID = try id(named: "喝水", in: engine)
        let eyesID = try id(named: "休息眼睛", in: engine)

        clock.advance(seconds: 2700) // 45:00: both due
        let due = engine.evaluate()
        #expect(Set(due.intents.map(\.reminderID)) == Set([waterID, eyesID]))
        #expect(engine.snapshot().reminders.allSatisfy { $0.isDue })

        #expect(engine.snooze(reminderID: waterID).rejection == nil)
        #expect(engine.complete(reminderID: eyesID).rejection == nil)

        let restarted = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)
        let snapshot = restarted.snapshot()
        let water = try #require(snapshot.reminders.first { $0.id == waterID })
        let eyes = try #require(snapshot.reminders.first { $0.id == eyesID })
        #expect(water.remainingSeconds == 300)
        #expect(water.isDue == false)
        #expect(eyes.remainingSeconds == 2700)
        #expect(eyes.isDue == false)
        #expect(snapshot.completionEvents.count == 1)
        #expect(snapshot.completionEvents.first?.reminderID == eyesID)
        #expect(restarted.evaluate().intents.isEmpty)
    }
}
