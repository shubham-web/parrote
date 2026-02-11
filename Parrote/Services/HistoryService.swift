import Foundation

/// Persists dictation records and audio files to ~/Library/Application Support/Parrote/.
final class HistoryService {

    static let shared = HistoryService()

    private let fileManager = FileManager.default

    private var appSupportDir: URL {
        let dir = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Parrote", isDirectory: true)
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var audioDir: URL {
        let dir = appSupportDir.appendingPathComponent("audio", isDirectory: true)
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var historyFileURL: URL {
        appSupportDir.appendingPathComponent("history.json")
    }

    // MARK: - Audio File Management

    /// Move a recorded audio file from temp to permanent storage.
    /// Returns the filename (relative to audioDir) used for storage.
    func moveAudioToPermanentStorage(tempURL: URL) throws -> String {
        let fileName = "\(UUID().uuidString).wav"
        let destURL = audioDir.appendingPathComponent(fileName)
        try fileManager.moveItem(at: tempURL, to: destURL)
        return fileName
    }

    /// Get the full URL for a stored audio file.
    func audioURL(for record: DictationRecord) -> URL {
        audioDir.appendingPathComponent(record.audioFileName)
    }

    // MARK: - Record Persistence

    func save(record: DictationRecord) {
        var records = loadAll()

        if let index = records.firstIndex(where: { $0.id == record.id }) {
            records[index] = record
        } else {
            records.insert(record, at: 0)
        }

        // Enforce time-based retention (0 = forever)
        let retentionDays = UserDefaults.standard.integer(forKey: "historyRetentionDays")
        if retentionDays > 0 {
            let cutoff = Date().addingTimeInterval(-Double(retentionDays) * 86400)
            let expired = records.filter { $0.date < cutoff }
            for r in expired {
                let url = audioDir.appendingPathComponent(r.audioFileName)
                try? fileManager.removeItem(at: url)
            }
            records.removeAll { $0.date < cutoff }
        }

        writeRecords(records)
    }

    func loadAll() -> [DictationRecord] {
        guard fileManager.fileExists(atPath: historyFileURL.path) else { return [] }
        do {
            let data = try Data(contentsOf: historyFileURL)
            let records = try JSONDecoder().decode([DictationRecord].self, from: data)
            return records.sorted { $0.date > $1.date }
        } catch {
            print("[HistoryService] Failed to load history: \(error)")
            return []
        }
    }

    func deleteRecord(id: UUID) {
        var records = loadAll()
        if let index = records.firstIndex(where: { $0.id == id }) {
            let record = records.remove(at: index)
            let url = audioDir.appendingPathComponent(record.audioFileName)
            try? fileManager.removeItem(at: url)
            writeRecords(records)
        }
    }

    func clearAll() {
        let records = loadAll()
        for record in records {
            let url = audioDir.appendingPathComponent(record.audioFileName)
            try? fileManager.removeItem(at: url)
        }
        writeRecords([])
    }

    // MARK: - Private

    static let didChangeNotification = Notification.Name("HistoryServiceDidChange")

    private func writeRecords(_ records: [DictationRecord]) {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(records)
            try data.write(to: historyFileURL, options: .atomic)
            NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
        } catch {
            print("[HistoryService] Failed to write history: \(error)")
        }
    }

    private init() {}
}
