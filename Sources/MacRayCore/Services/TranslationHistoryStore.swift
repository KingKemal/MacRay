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
        translatedText: String,
        mergeProgressivePrefixWindowSeconds: TimeInterval = 25
    ) -> [TranslationHistoryEntry] {
        let src = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let dst = translatedText.trimmingCharacters(in: .whitespacesAndNewlines)
        // Never record empty or untranslated identical-text entries into History
        guard !src.isEmpty,
              !dst.isEmpty,
              src.caseInsensitiveCompare(dst) != .orderedSame else {
            return entries
        }

        let now = Date()

        // If the newest entry is part of the same progressive typing phrase (same language pair,
        // recent, and shares a prefix in either direction), update it in place instead of spamming fragments.
        if let latest = entries.first,
           latest.sourceLanguageCode == sourceLanguageCode,
           latest.targetLanguageCode == targetLanguageCode,
           abs(now.timeIntervalSince(latest.timestamp)) <= mergeProgressivePrefixWindowSeconds {
            let prevLower = latest.sourceText.lowercased()
            let curLower = src.lowercased()
            let sharesPrefix = curLower.hasPrefix(prevLower) || prevLower.hasPrefix(curLower)
            if sharesPrefix {
                entries[0] = TranslationHistoryEntry(
                    id: latest.id,
                    sourceLanguageCode: sourceLanguageCode,
                    targetLanguageCode: targetLanguageCode,
                    sourceText: src,
                    translatedText: dst,
                    timestamp: now
                )
                persist()
                return entries
            }
        }

        // Deduplicate identical existing pairs and promote to top
        entries.removeAll {
            $0.sourceLanguageCode == sourceLanguageCode &&
            $0.targetLanguageCode == targetLanguageCode &&
            $0.sourceText == src
        }
        let item = TranslationHistoryEntry(
            sourceLanguageCode: sourceLanguageCode,
            targetLanguageCode: targetLanguageCode,
            sourceText: src,
            translatedText: dst,
            timestamp: now
        )
        entries.insert(item, at: 0)
        if entries.count > maxEntries {
            entries = Array(entries.prefix(maxEntries))
        }
        persist()
        return entries
    }

    @discardableResult
    public func mergeSyncedEntries(_ incoming: [TranslationHistoryEntry]) -> [TranslationHistoryEntry] {
        guard !incoming.isEmpty else { return entries }
        var combined = entries
        for item in incoming {
            let cleanSrc = item.sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanDst = item.translatedText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanSrc.isEmpty,
                  !cleanDst.isEmpty,
                  cleanSrc.caseInsensitiveCompare(cleanDst) != .orderedSame else {
                continue
            }
            let exists = combined.contains {
                $0.id == item.id ||
                ($0.sourceLanguageCode == item.sourceLanguageCode &&
                 $0.targetLanguageCode == item.targetLanguageCode &&
                 $0.sourceText == cleanSrc)
            }
            if !exists {
                combined.append(item)
            }
        }
        combined.sort { $0.timestamp > $1.timestamp }
        entries = Array(combined.prefix(maxEntries))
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
