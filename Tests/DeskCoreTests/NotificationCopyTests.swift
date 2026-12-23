import Testing
import Foundation
import DeskCore
@testable import DeskLocalization

@Suite("Notification copy")
struct NotificationCopyTests {
    @Test("Reminder notification text is the reminder's own configured copy, never translated")
    func reminderCopyIsUserText() {
        #expect(NotificationCopy.reminderTitle(reminderName: "多喝水") == "多喝水")
        #expect(NotificationCopy.reminderTitle(reminderName: "Stretch") == "Stretch")
        #expect(NotificationCopy.reminderBody(message: "该喝水了") == "该喝水了")
        #expect(NotificationCopy.reminderBody(message: "Time for a walk") == "Time for a walk")
        #expect(NotificationCopy.reminderBody(message: "Custom 300 ml!") == "Custom 300 ml!")
    }

    @Test("Notification intents from the core carry the reminder's configured name and message untouched")
    func intentCarriesConfiguredCopy() throws {
        let clock = TestDueClock(Date(timeIntervalSince1970: 1_800_000_000))
        let store = InMemoryStore()
        let engine = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)
        var doc = store.saved!
        doc.reminders[0].message = "Custom text / 自定义"
        store.saved = doc
        let reloaded = try DeskEngine(clock: clock, calendar: TestCalendar.shanghai, store: store)

        clock.advance(seconds: 1800)
        let outcome = reloaded.evaluate()
        let intent = try #require(outcome.intents.first)
        #expect(intent.title == "喝水")
        #expect(intent.message == "Custom text / 自定义")
        #expect(NotificationCopy.reminderTitle(reminderName: intent.title) == "喝水")
        #expect(NotificationCopy.reminderBody(message: intent.message) == "Custom text / 自定义")
    }

    @Test("Permission guidance exists in both languages with the System Settings path")
    func guidanceIsLocalized() {
        let zh = DeskLocalization.string(.permissionGuidance, language: .zhHans)
        let en = DeskLocalization.string(.permissionGuidance, language: .en)
        #expect(zh.contains("系统设置"))
        #expect(en.contains("System Settings"))
        #expect(zh != en)
    }
}

final class TestDueClock: Clock {
    var now: Date
    init(_ now: Date) { self.now = now }
    func advance(seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}

final class InMemoryStore: DocumentStore {
    var saved: DeskDocument?
    func load() throws -> DeskDocument? { saved }
    func save(_ document: DeskDocument) throws { saved = document }
}
