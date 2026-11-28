import Foundation

/// Stores custom exception words and local user dictionary entries in JSON format.
/// Never logs or persists raw typing history — only words explicitly added by the user.
public actor DictionaryStore {
    private let fileURL: URL
    private var customWords: Set<String>

    /// Built-in high-confidence technical terms, code keywords, and common EN/RU words
    /// that must never be corrupted by layout auto-switching.
    public static let builtInProtectedWords: Set<String> = [
        // Programming & CLI keywords
        "swift", "xcode", "macos", "ios", "git", "github", "gitlab", "json", "yaml", "toml",
        "http", "https", "html", "css", "sql", "api", "sdk", "cli", "ssh", "ssl", "tls",
        "docker", "kubernetes", "python", "rust", "golang", "kotlin", "java", "react", "vue",
        "npm", "brew", "sudo", "chmod", "grep", "curl", "wget", "bash", "zsh", "fish",
        "async", "await", "actor", "struct", "class", "enum", "func", "import", "return",
        "public", "private", "internal", "guard", "defer", "throw", "throws", "try", "catch",
        "true", "false", "nil", "null", "void", "bool", "int", "string", "double", "float",
        "uuid", "url", "uri", "utf8", "ascii", "regex", "oauth", "jwt", "grpc", "rest",
        "cpu", "gpu", "ram", "ssd", "arm64", "mlx", "gguf", "onnx", "coreml", "ane",
        "iphone", "ipad", "macbook", "airpods", "macray",
        // Common English words & anglicisms used in Russian tech chat
        "ok", "okay", "fix", "bug", "pr", "mr", "qa", "ui", "ux", "ci", "cd", "devops",
        "backend", "frontend", "fullstack", "deploy", "commit", "push", "pull", "merge",
        "branch", "stash", "rebase", "cherry", "tag", "release", "build", "test", "debug",
        "hello", "world", "thanks", "please", "sorry", "yes", "no", "the", "and", "for",
        "with", "from", "this", "that", "have", "not", "you", "are", "was", "were",
        // Common Russian words
        "привет", "спасибо", "пожалуйста", "здравствуйте", "хорошо", "ладно", "да", "нет",
        "когда", "почему", "потому", "чтобы", "сейчас", "сегодня", "завтра", "вчера",
        "работа", "проект", "задача", "код", "текст", "слово", "язык", "раскладка",
        "клавиатура", "перевод", "настройки", "приложение", "система", "файл",
    ]

    public init(directoryURL: URL? = nil) {
        let baseDir = directoryURL ?? SettingsStore.defaultApplicationSupportDirectory()
        self.fileURL = baseDir.appendingPathComponent("dictionary.json")
        if let data = try? Data(contentsOf: fileURL),
           let loaded = try? JSONDecoder().decode([String].self, from: data) {
            self.customWords = Set(loaded.map { $0.lowercased() })
        } else {
            self.customWords = []
        }
    }

    public func allCustomWords() -> [String] {
        customWords.sorted()
    }

    public func contains(_ word: String) -> Bool {
        let normalized = word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return false }
        return customWords.contains(normalized) || Self.builtInProtectedWords.contains(normalized)
    }

    public func isCustomWord(_ word: String) -> Bool {
        customWords.contains(word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    @discardableResult
    public func addWord(_ word: String) throws -> Bool {
        let normalized = word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return false }
        let inserted = customWords.insert(normalized).inserted
        if inserted {
            try persist()
        }
        return inserted
    }

    public func removeWord(_ word: String) throws {
        let normalized = word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if customWords.remove(normalized) != nil {
            try persist()
        }
    }

    public func replaceAllCustomWords(_ words: [String]) throws {
        customWords = Set(words.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }.filter { !$0.isEmpty })
        try persist()
    }

    private func persist() throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(customWords.sorted())
        try data.write(to: fileURL, options: .atomic)
    }
}
