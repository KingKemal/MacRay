import Foundation

public actor SettingsStore {
    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var cachedSettings: MacRaySettings

    public init(directoryURL: URL? = nil) {
        let baseDir = directoryURL ?? Self.defaultApplicationSupportDirectory()
        self.fileURL = baseDir.appendingPathComponent("settings.json")
        self.encoder = JSONEncoder()
        self.encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.decoder = JSONDecoder()

        if let data = try? Data(contentsOf: fileURL),
           let loaded = try? decoder.decode(MacRaySettings.self, from: data) {
            self.cachedSettings = loaded
        } else {
            self.cachedSettings = MacRaySettings()
        }
    }

    public static func defaultApplicationSupportDirectory() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return appSupport.appendingPathComponent("MacRay", isDirectory: true)
    }

    public func load() -> MacRaySettings {
        cachedSettings
    }

    public func save(_ settings: MacRaySettings) throws {
        cachedSettings = settings
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try encoder.encode(settings)
        try data.write(to: fileURL, options: .atomic)
    }

    public func exportBackup(dictionaryWords: [String]) throws -> Data {
        let bundle = MacRayBackupBundle(
            settings: cachedSettings,
            customDictionaryWords: dictionaryWords
        )
        return try encoder.encode(bundle)
    }

    public func importBackup(from data: Data) throws -> MacRayBackupBundle {
        let bundle = try decoder.decode(MacRayBackupBundle.self, from: data)
        try save(bundle.settings)
        return bundle
    }
}
