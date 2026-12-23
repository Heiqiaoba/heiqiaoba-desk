import Testing
import Foundation
@testable import DeskStorage
@testable import DeskCore

/// Each test gets its own temporary directory; nothing touches the real Application Support directory.
struct TempDirectory {
    let url: URL
    init() throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("heiqiaoba-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
    func cleanUp() { try? FileManager.default.removeItem(at: url) }
    var fileURL: URL { url.appendingPathComponent("data.json") }
}

@Suite("DeskStorage")
struct StoreTests {
    @Test("Save then load round-trips the document")
    func roundTrip() throws {
        let dir = try TempDirectory(); defer { dir.cleanUp() }
        let store = LocalJSONStore(fileURL: dir.fileURL)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let doc = DeskDocument(reminders: [Reminder(name: "喝水", message: "该喝水了", intervalMinutes: 30, recordsWater: true, nextDueAt: now.addingTimeInterval(1800))], dailyGoalML: 1800, language: .en)

        try store.save(doc)
        let loaded = try store.load()

        #expect(loaded == doc)
    }

    @Test("Missing file loads as nil instead of failing")
    func missingFileReturnsNil() throws {
        let dir = try TempDirectory(); defer { dir.cleanUp() }
        let store = LocalJSONStore(fileURL: dir.fileURL)

        #expect(try store.load() == nil)
    }

    @Test("Save creates the parent directory and a readable UTF-8 JSON file")
    func createsDirectoryAndReadableJSON() throws {
        let dir = try TempDirectory(); defer { dir.cleanUp() }
        let nested = dir.url.appendingPathComponent("Application Support/HeiQiaoBa Desk", isDirectory: true)
        let fileURL = nested.appendingPathComponent("data.json")
        let store = LocalJSONStore(fileURL: fileURL)
        let doc = DeskDocument(reminders: [], dailyGoalML: 2000, language: .zhHans)

        try store.save(doc)

        let raw = try Data(contentsOf: fileURL)
        let object = try JSONSerialization.jsonObject(with: raw) as? [String: Any]
        #expect(object?["version"] as? Int == 1)
        #expect(object?["dailyGoalML"] as? Int == 2000)
    }

    @Test("Overwrite is atomic and leaves no temporary or partial files behind")
    func atomicOverwrite() throws {
        let dir = try TempDirectory(); defer { dir.cleanUp() }
        let store = LocalJSONStore(fileURL: dir.fileURL)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let first = DeskDocument(reminders: [Reminder(name: "喝水", message: "该喝水了", intervalMinutes: 30, recordsWater: true, nextDueAt: now)], dailyGoalML: 2000, language: .zhHans)
        try store.save(first)

        let second = DeskDocument(reminders: [Reminder(name: "喝水", message: "该喝水了", intervalMinutes: 30, recordsWater: true, nextDueAt: now), Reminder(name: "休息眼睛", message: "让眼睛休息一下", intervalMinutes: 45, recordsWater: false, nextDueAt: now)], dailyGoalML: 2500, language: .en)
        try store.save(second)

        let directoryEntries = try FileManager.default.contentsOfDirectory(atPath: dir.url.path)
        #expect(directoryEntries == ["data.json"])
        #expect(try store.load() == second)
        let raw = try Data(contentsOf: dir.fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        #expect((try? decoder.decode(DeskDocument.self, from: raw)) == second)
    }

    @Test("Corrupt file is backed up, never silently overwritten, and loads as nil for a fresh seed")
    func corruptFileBackedUp() throws {
        let dir = try TempDirectory(); defer { dir.cleanUp() }
        let garbage = Data("{ definitely not valid json".utf8)
        try garbage.write(to: dir.fileURL)
        let store = LocalJSONStore(fileURL: dir.fileURL, now: { Date(timeIntervalSince1970: 1_800_000_000) })

        let loaded = try store.load()

        #expect(loaded == nil)
        let entries = try FileManager.default.contentsOfDirectory(atPath: dir.url.path).sorted()
        let backups = entries.filter { $0.contains("backup") }
        #expect(backups.count == 1)
        let backupData = try Data(contentsOf: dir.url.appendingPathComponent(backups[0]))
        #expect(backupData == garbage)
        #expect(!entries.contains("data.json")) // original was moved aside, not overwritten

        // Engine then writes default data to a fresh path; the backup stays untouched.
        _ = try DeskEngine(clock: FixedClock(Date(timeIntervalSince1970: 1_800_000_000)), calendar: Calendar(identifier: .gregorian), store: store)
        let reloaded = try store.load()
        #expect(reloaded?.reminders.map(\.name) == ["喝水", "休息眼睛"])
        #expect(try Data(contentsOf: dir.url.appendingPathComponent(backups[0])) == garbage)
    }

    @Test("First launch through the store seeds the default document on disk exactly once")
    func firstLaunchSeedsDisk() throws {
        let dir = try TempDirectory(); defer { dir.cleanUp() }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let store = LocalJSONStore(fileURL: dir.fileURL)
        let engine = try DeskEngine(clock: FixedClock(now), calendar: Calendar(identifier: .gregorian), store: store)
        #expect(engine.snapshot().reminders.map(\.name) == ["喝水", "休息眼睛"])

        let onDisk = try LocalJSONStore(fileURL: dir.fileURL).load()
        #expect(onDisk?.reminders.map(\.intervalMinutes) == [30, 45])
        #expect(onDisk?.reminders.map(\.recordsWater) == [true, false])
        #expect(onDisk?.reminders[0].nextDueAt == now.addingTimeInterval(1800))
        #expect(onDisk?.reminders[1].nextDueAt == now.addingTimeInterval(2700))
        #expect(onDisk?.dailyGoalML == 2000)
        #expect(onDisk?.language == .zhHans)
    }
}

struct FixedClock: Clock {
    let now: Date
    init(_ now: Date) { self.now = now }
}
