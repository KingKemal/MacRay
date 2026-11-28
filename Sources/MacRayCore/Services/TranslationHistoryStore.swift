import Foundation

public struct TranslationHistoryEntry: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let sourceLanguageCode: String
    public let targetLanguageCode: String
    public let sourceText: String
    public let translatedText: String
    public let timestamp: Date

    public init(
        id: UUID = UUID(),
        sourceLanguageCode: String,
        targetLanguageCode: String,
        sourceText: String,
        translatedText: String,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.sourceLanguageCode = sourceLanguageCode
        self.targetLanguageCode = targetLanguageCode
        self.sourceText = sourceText
        self.translatedText = translatedText
        self.timestamp = timestamp
    }
}

/// Persists the last 10 Menu Bar Translator entries locally in `~/Library/Application Support/MacRay/translation_history.json`.
public actor TranslationHistoryStore {
    private let fileURL: URL
    private let maxEntries: Int
    private var entries: [TranslationHistoryEntry]

    public init(directoryURL: URL? = nil, maxEntries: Int = 10) {
        let baseDir = directoryURL ?? SettingsStore.defaultApplicationSupportDirectory()
        self.fileURL = baseDir.appendingPathComponent("translation_history.json")
        self.maxEntries = max(1, maxEntries)
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([TranslationHistoryEntry].self, from: data) {
            self.entries = Array(decoded.prefix(self.maxEntries))
        } else {
            self.entries = []
        }
    }

    public func allEntries() -> [TranslationHistoryEntry] {
        entries
    }

    @discardableResult
    public func record(
        sourceLanguageCode: String,
        targetLanguageCode: String,
        sourceText: String,
        translatedText: String
    ) -> [TranslationHistoryEntry] {
        let src = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let dst = translatedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !src.isEmpty, !dst.isEmpty else { return entries }

        // Deduplicate identical consecutive or existing pairs and promote to top
        entries.removeAll {
            $0.sourceLanguageCode == sourceLanguageCode &&
            $0.targetLanguageCode == targetLanguageCode &&
            $0.sourceText == src
        }
        let item = TranslationHistoryEntry(
            sourceLanguageCode: sourceLanguageCode,
            targetLanguageCode: targetLanguageCode,
            sourceText: src,
            translatedText: dst
        )
        entries.insert(item, at: 0)
        if entries.count > maxEntries {
            entries = Array(entries.prefix(maxEntries))
        }
        persist()
        return entries
    }

    public func clearAll() {
        entries.removeAll()
        persist()
    }

    private func persist() {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(entries) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
