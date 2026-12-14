import Foundation

public enum ErrorLogLevel: String, Codable, Sendable {
    case info = "INFO"
    case warn = "WARN"
    case error = "ERROR"
}

/// Privacy-preserving local diagnostic logger writing non-sensitive operational events
/// (event tap status, permission state, translation/update errors) to `~/Library/Logs/MacRay/macray.log`.
/// NEVER logs typed text, clipboard contents, passwords, or API keys.
public actor ErrorLogService {
    private let fileURL: URL
    private let maxFileSizeBytes: Int
    private let formatter: ISO8601DateFormatter

    public init(fileURL: URL? = nil, maxFileSizeBytes: Int = 1024 * 1024) {
        self.fileURL = fileURL ?? Self.defaultLogFileURL()
        self.maxFileSizeBytes = max(16 * 1024, maxFileSizeBytes)
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        self.formatter = fmt
    }

    public static func defaultLogDirectoryURL() -> URL {
        let libraryDir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library", isDirectory: true)
        return libraryDir
            .appendingPathComponent("Logs", isDirectory: true)
            .appendingPathComponent("MacRay", isDirectory: true)
    }

    public static func defaultLogFileURL() -> URL {
        defaultLogDirectoryURL().appendingPathComponent("macray.log")
    }

    public func logDirectoryURL() -> URL {
        _ = ensureLogFileExists()
        return fileURL.deletingLastPathComponent()
    }

    /// Strips any accidental API keys, bearer tokens, or query-string secrets before writing to disk.
    public static func redactSensitiveTokens(_ message: String) -> String {
        var sanitized = message
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")

        let patterns: [(String, String)] = [
            (#"AIza[0-9A-Za-z\-_]{10,}"#, "[REDACTED_API_KEY]"),
            (#"AQ\.[0-9A-Za-z\-_.]{10,}"#, "[REDACTED_API_KEY]"),
            (#"gsk_[0-9A-Za-z\-_]{10,}"#, "[REDACTED_API_KEY]"),
            (#"sk-[0-9A-Za-z\-_]{10,}"#, "[REDACTED_API_KEY]"),
            (#"([?&]key=)[^&\s]+"#, "$1[REDACTED]"),
            (#"(x-goog-api-key\s*[:=]\s*)[^\s,;\"']+"#, "$1[REDACTED]"),
            (#"(Bearer\s+)[A-Za-z0-9\-._~+/]+=*"#, "$1[REDACTED_TOKEN]"),
            (#"(api[_-]?key\s*[:=]\s*)[^\s,;\"']+"#, "$1[REDACTED]"),
            (#"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#, "[REDACTED_EMAIL]"),
        ]

        for (pattern, replacement) in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(sanitized.startIndex..., in: sanitized)
                sanitized = regex.stringByReplacingMatches(in: sanitized, options: [], range: range, withTemplate: replacement)
            }
        }
        return sanitized
    }

    public func ensureLogFileExists() -> URL {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: fileURL.path) {
            let header = "# MacRay macOS Desktop (arm64) Diagnostics Log (non-sensitive events only; no typed text, clipboard, passwords, or keys)\n"
            try? Data(header.utf8).write(to: fileURL, options: .atomic)
        }
        return fileURL
    }

    public func log(_ level: ErrorLogLevel, category: String, message: String) {
        _ = ensureLogFileExists()
        rotateIfNeeded()

        let timestamp = formatter.string(from: Date())
        let safeCategory = category.trimmingCharacters(in: .whitespacesAndNewlines)
        let safeMessage = Self.redactSensitiveTokens(message)
        let line = "[\(timestamp)] [\(level.rawValue)] [\(safeCategory)] \(safeMessage)\n"

        guard let data = line.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: fileURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    public func recentLines(limit: Int = 80, errorsAndWarningsOnly: Bool = false) -> [String] {
        _ = ensureLogFileExists()
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return []
        }
        let allLines = content
            .split(whereSeparator: \.isNewline)
            .map(String.init)
            .filter { line in
                guard !line.isEmpty, !line.hasPrefix("#") else { return false }
                if errorsAndWarningsOnly {
                    return line.contains("[WARN]") || line.contains("[ERROR]")
                }
                return true
            }
        guard limit > 0, allLines.count > limit else { return allLines }
        return Array(allLines.suffix(limit))
    }

    public func clearLogs() {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let header = "# MacRay macOS Desktop (arm64) Diagnostics Log (non-sensitive events only; no typed text, clipboard, passwords, or keys)\n"
        try? Data(header.utf8).write(to: fileURL, options: .atomic)
        log(.info, category: "Diagnostics", message: "Log cleared by user")
    }

    public func buildDiagnosticReport(
        appVersion: String,
        buildNumber: String,
        macOSVersion: String,
        accessibilityGranted: Bool,
        eventTapRunning: Bool,
        hasGeminiKeyConfigured: Bool,
        maxLogLines: Int = 80,
        platformBranch: String = "macOS Desktop (Apple Silicon arm64 — MacRay macOS, not iOS/iPhone)",
        bundleIdentifier: String = "com.kingkemal.macray",
        aiProviderSummary: String? = nil,
        themeSummary: String? = nil,
        windowSummary: String? = nil,
        syncSummary: String? = nil
    ) -> String {
        let lines = recentLines(limit: maxLogLines)
        var sections: [String] = [
            "MacRay Diagnostics Report",
            "=========================",
            "Target Platform / Branch: \(platformBranch)",
            "Bundle Identifier: \(bundleIdentifier)",
            "App Version: \(appVersion) (build \(buildNumber))",
            "Architecture: arm64 (Apple Silicon)",
            "macOS: \(macOSVersion)",
            "Accessibility Permission: \(accessibilityGranted ? "Granted" : "Not Granted")",
            "Event Tap Active: \(eventTapRunning ? "Running" : "Stopped")",
            "Gemini API Key: \(hasGeminiKeyConfigured ? "Configured in Keychain (redacted)" : "Not Configured (Apple Offline)")",
        ]
        if let aiProviderSummary, !aiProviderSummary.isEmpty {
            sections.append("Translation Routing: \(aiProviderSummary)")
        }
        if let themeSummary, !themeSummary.isEmpty {
            sections.append("Theme: \(themeSummary)")
        }
        if let windowSummary, !windowSummary.isEmpty {
            sections.append("Window: \(windowSummary)")
        }
        if let syncSummary, !syncSummary.isEmpty {
            sections.append("Core / Sync: \(syncSummary)")
        }
        sections.append(contentsOf: [
            "Log File: \(fileURL.path)",
            "",
            "--- Recent Log Entries (\(lines.count)) ---",
        ])
        if lines.isEmpty {
            sections.append("(no log entries yet)")
        } else {
            sections.append(contentsOf: lines)
        }
        return sections.joined(separator: "\n")
    }

    private func rotateIfNeeded() {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let size = attrs[.size] as? Int,
              size > maxFileSizeBytes,
              let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return
        }
        let kept = content
            .split(whereSeparator: \.isNewline)
            .suffix(400)
            .joined(separator: "\n") + "\n"
        try? Data(kept.utf8).write(to: fileURL, options: .atomic)
    }
}
