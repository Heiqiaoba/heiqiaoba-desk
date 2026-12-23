import Foundation
import DeskCore

public enum LocalJSONStoreError: Error, Equatable {
    case corruptDocument(URL)
    case cannotCreateBackup(URL)
}

/// Persists the single versioned document as JSON on local disk and nowhere else.
/// - Missing file: `load()` returns nil so the engine can seed defaults.
/// - Corrupt file: the original file is moved aside to a timestamped backup next to it
///   and `load()` returns nil. It is never overwritten in place.
/// - Writes go to a temporary sibling then replace the destination atomically.
public final class LocalJSONStore: DocumentStore {
    public let fileURL: URL
    private let now: () -> Date

    public init(fileURL: URL, now: @escaping () -> Date = { Date() }) {
        self.fileURL = fileURL
        self.now = now
    }

    /// Default location: ~/Library/Application Support/HeiQiaoBa Desk/data.json
    public static func defaultFileURL(fileManager: FileManager = .default) -> URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("HeiQiaoBa Desk", isDirectory: true).appendingPathComponent("data.json")
    }

    public func load() throws -> DeskDocument? {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: fileURL.path) else { return nil }
        // A missing/unreadable file propagates; only undecodable content is backed up and treated as fresh.
        let data = try Data(contentsOf: fileURL)
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .millisecondsSince1970
            return try decoder.decode(DeskDocument.self, from: data)
        } catch {
            try backUpCorruptFile()
            return nil
        }
    }

    public func save(_ document: DeskDocument) throws {
        let fileManager = FileManager.default
        let directory = fileURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .millisecondsSince1970
        let data = try encoder.encode(document)

        let tempURL = directory.appendingPathComponent(".data.json.\(UUID().uuidString).tmp")
        do {
            try data.write(to: tempURL, options: [.withoutOverwriting])
            // Atomic replacement of the destination; the old content is never partially written.
            _ = try fileManager.replaceItemAt(fileURL, withItemAt: tempURL)
        } catch {
            try? fileManager.removeItem(at: tempURL)
            throw error
        }
    }

    private func backUpCorruptFile() throws {
        let fileManager = FileManager.default
        let directory = fileURL.deletingLastPathComponent()
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withYear, .withMonth, .withDay, .withTime, .withDashSeparatorInDate, .withColonSeparatorInTime]
        let stamp = formatter.string(from: now()).replacingOccurrences(of: ":", with: "-")
        var backupURL = directory.appendingPathComponent("data.json.backup-\(stamp)")
        var suffix = 1
        while fileManager.fileExists(atPath: backupURL.path) {
            backupURL = directory.appendingPathComponent("data.json.backup-\(stamp)-\(suffix)")
            suffix += 1
        }
        do {
            try fileManager.moveItem(at: fileURL, to: backupURL)
        } catch {
            throw LocalJSONStoreError.cannotCreateBackup(fileURL)
        }
    }
}
