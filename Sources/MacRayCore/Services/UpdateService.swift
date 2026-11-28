import Foundation

public struct SemanticVersion: Comparable, Equatable, Sendable {
    public let components: [Int]
    public let rawString: String

    public init(_ raw: String) {
        self.rawString = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = self.rawString
            .trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
            .split(separator: "-", maxSplits: 1)
            .first
            .map(String.init) ?? ""
        let parsed = cleaned.split(separator: ".").map { Int($0) ?? 0 }
        self.components = parsed.isEmpty ? [0] : parsed
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        let count = max(lhs.components.count, rhs.components.count)
        for idx in 0..<count {
            let l = idx < lhs.components.count ? lhs.components[idx] : 0
            let r = idx < rhs.components.count ? rhs.components[idx] : 0
            if l != r { return l < r }
        }
        return false
    }

    public static func == (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        let count = max(lhs.components.count, rhs.components.count)
        for idx in 0..<count {
            let l = idx < lhs.components.count ? lhs.components[idx] : 0
            let r = idx < rhs.components.count ? rhs.components[idx] : 0
            if l != r { return false }
        }
        return true
    }
}

public struct ReleaseInfo: Equatable, Sendable {
    public let versionString: String
    public let title: String
    public let releaseNotes: String
    public let releasePageURL: URL
    public let downloadableAssetURL: URL?
    public let downloadableAssetName: String?

    public init(
        versionString: String,
        title: String,
        releaseNotes: String,
        releasePageURL: URL,
        downloadableAssetURL: URL? = nil,
        downloadableAssetName: String? = nil
    ) {
        self.versionString = versionString
        self.title = title
        self.releaseNotes = releaseNotes
        self.releasePageURL = releasePageURL
        self.downloadableAssetURL = downloadableAssetURL
        self.downloadableAssetName = downloadableAssetName
    }
}

public enum UpdateCheckResult: Equatable, Sendable {
    case upToDate(currentVersion: String)
    case noReleasesPublished(currentVersion: String)
    case updateAvailable(ReleaseInfo)
    case skippedRecentlyChecked
    case failed(String)
}

private struct GitHubReleaseDTO: Decodable {
    struct AssetDTO: Decodable {
        let name: String
        let browser_download_url: String
    }
    let tag_name: String
    let name: String?
    let body: String?
    let html_url: String
    let assets: [AssetDTO]?
}

/// Non-intrusive GitHub Releases update checker.
/// Checks at most once per 24 hours automatically when enabled, or on explicit user click.
/// NEVER silently overwrites a running app — downloads `.dmg`/`.zip` to `~/Downloads` or opens the release page.
public actor UpdateService {
    private let currentVersion: SemanticVersion
    private let releaseAPIURL: URL
    private let checkIntervalSeconds: TimeInterval

    public init(
        currentVersionString: String = AppUpdateConfig.currentVersion,
        releaseAPIURL: URL = AppUpdateConfig.latestReleaseAPIURL,
        checkIntervalSeconds: TimeInterval = 86_400
    ) {
        self.currentVersion = SemanticVersion(currentVersionString)
        self.releaseAPIURL = releaseAPIURL
        self.checkIntervalSeconds = checkIntervalSeconds
    }

    public func shouldPerformAutomaticCheck(lastCheckDate: Date?, now: Date = Date()) -> Bool {
        guard let lastCheckDate else { return true }
        return now.timeIntervalSince(lastCheckDate) >= checkIntervalSeconds
    }

    public func checkForUpdates(force: Bool, lastCheckDate: Date?) async -> UpdateCheckResult {
        let (result, _) = await checkForUpdatesDetailed(force: force, lastCheckDate: lastCheckDate)
        return result
    }

    /// Checks GitHub Releases and also returns the latest release metadata (so release notes remain expandable even when up to date).
    public func checkForUpdatesDetailed(force: Bool, lastCheckDate: Date?) async -> (result: UpdateCheckResult, latestRelease: ReleaseInfo?) {
        if !force && !shouldPerformAutomaticCheck(lastCheckDate: lastCheckDate) {
            return (.skippedRecentlyChecked, nil)
        }

        var request = URLRequest(url: releaseAPIURL)
        request.timeoutInterval = 12
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("MacRay/\(AppUpdateConfig.currentVersion)", forHTTPHeaderField: "User-Agent")

        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = false
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return (.failed("Invalid server response"), nil)
            }
            if http.statusCode == 404 {
                return (.noReleasesPublished(currentVersion: currentVersion.rawString), nil)
            }
            if http.statusCode == 403 || http.statusCode == 429 {
                return (.failed("GitHub API rate limit reached — please try again later"), nil)
            }
            guard (200..<300).contains(http.statusCode) else {
                return (.failed("GitHub API HTTP \(http.statusCode)"), nil)
            }
            let result = Self.evaluateReleasePayload(data: data, currentVersion: currentVersion)
            let parsedInfo = Self.parseReleaseInfo(from: data)
            return (result, parsedInfo)
        } catch {
            return (.failed(error.localizedDescription), nil)
        }
    }

    /// Parses GitHub release metadata regardless of whether it is newer than the installed version.
    public static func parseReleaseInfo(from data: Data) -> ReleaseInfo? {
        guard let dto = try? JSONDecoder().decode(GitHubReleaseDTO.self, from: data) else {
            return nil
        }
        let trimmedTag = dto.tag_name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTag.isEmpty else { return nil }
        let pageURL = URL(string: dto.html_url) ?? AppUpdateConfig.releasesPageURL
        let preferredAsset = dto.assets?.first(where: {
            let lower = $0.name.lowercased()
            return lower.hasSuffix(".dmg") || lower.hasSuffix(".zip")
        })
        let assetURL = preferredAsset.flatMap { URL(string: $0.browser_download_url) }

        return ReleaseInfo(
            versionString: trimmedTag.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")),
            title: dto.name?.isEmpty == false ? dto.name! : "MacRay \(trimmedTag)",
            releaseNotes: dto.body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            releasePageURL: pageURL,
            downloadableAssetURL: assetURL,
            downloadableAssetName: preferredAsset?.name
        )
    }

    /// Converts GitHub Release Markdown into clean, readable plain text with tidy bullet points for expandable UI.
    public static func formatReleaseNotes(_ rawMarkdown: String) -> String {
        let trimmed = rawMarkdown.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        var cleanedLines: [String] = []
        for rawLine in trimmed.components(separatedBy: .newlines) {
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            if line == "---" || line == "***" { continue }
            if line.isEmpty {
                if cleanedLines.last?.isEmpty == false {
                    cleanedLines.append("")
                }
                continue
            }
            // Convert Markdown headings to crisp section labels
            while line.hasPrefix("#") {
                line.removeFirst()
            }
            line = line.trimmingCharacters(in: .whitespaces)
            // Convert `- ` or `* ` bullets to clean `• `
            if line.hasPrefix("- ") || line.hasPrefix("* ") {
                line = "• " + line.dropFirst(2).trimmingCharacters(in: .whitespaces)
            }
            // Strip raw Markdown bold/code wrappers for clean native typography
            line = line
                .replacingOccurrences(of: "**", with: "")
                .replacingOccurrences(of: "__", with: "")
                .replacingOccurrences(of: "`", with: "")
            cleanedLines.append(line)
        }
        return cleanedLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Pure parser & version comparator (unit-testable offline).
    public static func evaluateReleasePayload(
        data: Data,
        currentVersion: SemanticVersion
    ) -> UpdateCheckResult {
        if let rawText = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           rawText.isEmpty || rawText == "[]" || rawText == "{}" {
            return .noReleasesPublished(currentVersion: currentVersion.rawString)
        }
        do {
            let dto = try JSONDecoder().decode(GitHubReleaseDTO.self, from: data)
            let trimmedTag = dto.tag_name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedTag.isEmpty else {
                return .noReleasesPublished(currentVersion: currentVersion.rawString)
            }
            let remoteVersion = SemanticVersion(trimmedTag)
            guard remoteVersion > currentVersion else {
                return .upToDate(currentVersion: currentVersion.rawString)
            }
            let pageURL = URL(string: dto.html_url) ?? AppUpdateConfig.releasesPageURL
            let preferredAsset = dto.assets?.first(where: {
                let lower = $0.name.lowercased()
                return lower.hasSuffix(".dmg") || lower.hasSuffix(".zip")
            })
            let assetURL = preferredAsset.flatMap { URL(string: $0.browser_download_url) }

            let info = ReleaseInfo(
                versionString: dto.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")),
                title: dto.name?.isEmpty == false ? dto.name! : "MacRay \(dto.tag_name)",
                releaseNotes: dto.body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                releasePageURL: pageURL,
                downloadableAssetURL: assetURL,
                downloadableAssetName: preferredAsset?.name
            )
            return .updateAvailable(info)
        } catch {
            return .failed("Failed to parse GitHub release metadata")
        }
    }

    /// Downloads a `.dmg` or `.zip` release asset cleanly into `~/Downloads` without overwriting the running app.
    public func downloadAssetToDownloads(from url: URL, suggestedFilename: String) async throws -> URL {
        let downloadsDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
        let destination = downloadsDir.appendingPathComponent(suggestedFilename)

        let config = URLSessionConfiguration.ephemeral
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        let (tempURL, response) = try await session.download(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: tempURL, to: destination)
        return destination
    }
}
