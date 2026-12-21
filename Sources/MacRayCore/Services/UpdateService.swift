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

public struct ReleaseInfo: Codable, Equatable, Sendable {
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
    case rateLimited(retryAfter: Date?)
    case failed(String)
}

public struct UpdateHTTPResponse: Sendable {
    public let statusCode: Int
    public let data: Data
    public let headers: [String: String]

    public init(statusCode: Int, data: Data, headers: [String: String] = [:]) {
        self.statusCode = statusCode
        self.data = data
        self.headers = headers
    }

    public func headerValue(for name: String) -> String? {
        let target = name.lowercased()
        return headers.first(where: { $0.key.lowercased() == target })?.value
    }
}

public protocol UpdateHTTPClient: Sendable {
    func fetch(url: URL, etag: String?, userAgent: String) async throws -> UpdateHTTPResponse
}

public struct URLSessionUpdateHTTPClient: UpdateHTTPClient {
    public init() {}

    public func fetch(url: URL, etag: String?, userAgent: String) async throws -> UpdateHTTPResponse {
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        if let etag, !etag.isEmpty {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }

        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = false
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        var headerMap: [String: String] = [:]
        for (k, v) in http.allHeaderFields {
            if let keyStr = k as? String, let valStr = v as? String {
                headerMap[keyStr] = valStr
            } else if let keyStr = k as? String {
                headerMap[keyStr] = String(describing: v)
            }
        }
        return UpdateHTTPResponse(statusCode: http.statusCode, data: data, headers: headerMap)
    }
}

private struct UpdateCheckCache: Codable, Sendable {
    var etag: String?
    var lastAttemptDate: Date?
    var lastSuccessfulCheckDate: Date?
    var backoffUntilDate: Date?
    var lastFailureKind: String?
    var cachedRelease: ReleaseInfo?
    var noReleasesPublished: Bool?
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

/// Non-intrusive GitHub Releases update checker with persistent ETag/304 caching and rate-limit backoff.
/// Checks at most once per 24 hours automatically when enabled, or on explicit user click.
/// NEVER silently overwrites a running app — downloads `.dmg`/`.zip` to `~/Downloads` or opens the release page.
public actor UpdateService {
    private let currentVersion: SemanticVersion
    private let releaseAPIURL: URL
    private let checkIntervalSeconds: TimeInterval
    private let cacheFileURL: URL
    private let httpClient: any UpdateHTTPClient
    private var cache: UpdateCheckCache

    public static let defaultRateLimitBackoffSeconds: TimeInterval = 3_600
    public static let minRateLimitBackoffSeconds: TimeInterval = 900
    public static let maxRateLimitBackoffSeconds: TimeInterval = 21_600
    public static let transientFailureBackoffSeconds: TimeInterval = 1_800

    public init(
        currentVersionString: String = AppUpdateConfig.currentVersion,
        releaseAPIURL: URL = AppUpdateConfig.latestReleaseAPIURL,
        checkIntervalSeconds: TimeInterval = 86_400,
        cacheFileURL: URL? = nil,
        httpClient: any UpdateHTTPClient = URLSessionUpdateHTTPClient()
    ) {
        self.currentVersion = SemanticVersion(currentVersionString)
        self.releaseAPIURL = releaseAPIURL
        self.checkIntervalSeconds = checkIntervalSeconds
        let resolvedCacheURL = cacheFileURL ?? Self.defaultCacheFileURL()
        self.cacheFileURL = resolvedCacheURL
        self.httpClient = httpClient
        self.cache = Self.loadCache(from: resolvedCacheURL)
    }

    public static func defaultCacheFileURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("MacRay", isDirectory: true)
            .appendingPathComponent("update_cache.json")
    }

    private static func loadCache(from url: URL) -> UpdateCheckCache {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(UpdateCheckCache.self, from: data) else {
            return UpdateCheckCache()
        }
        return decoded
    }

    private func persistCache() {
        let dir = cacheFileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(cache) {
            try? data.write(to: cacheFileURL, options: .atomic)
        }
    }

    public func shouldPerformAutomaticCheck(lastCheckDate: Date?, now: Date = Date()) -> Bool {
        if let backoffUntil = cache.backoffUntilDate, now < backoffUntil {
            return false
        }
        let effectiveLastSuccess = [lastCheckDate, cache.lastSuccessfulCheckDate]
            .compactMap { $0 }
            .max()
        guard let effectiveLastSuccess else { return true }
        return now.timeIntervalSince(effectiveLastSuccess) >= checkIntervalSeconds
    }

    public func checkForUpdates(force: Bool, lastCheckDate: Date?, now: Date = Date()) async -> UpdateCheckResult {
        let (result, _) = await checkForUpdatesDetailed(force: force, lastCheckDate: lastCheckDate, now: now)
        return result
    }

    /// Checks GitHub Releases using conditional ETag (`If-None-Match` -> `304 Not Modified`) and
    /// persistent rate-limit/network backoff so repeated launches never spam GitHub API or logs.
    private func resolvedFallbackReleaseInfo() -> ReleaseInfo {
        if let cached = cache.cachedRelease, SemanticVersion(cached.versionString) >= currentVersion {
            return cached
        }
        return AppUpdateConfig.localFallbackReleaseInfo(forVersion: currentVersion.rawString)
    }

    public func checkForUpdatesDetailed(
        force: Bool,
        lastCheckDate: Date?,
        now: Date = Date()
    ) async -> (result: UpdateCheckResult, latestRelease: ReleaseInfo?) {
        if !force && !shouldPerformAutomaticCheck(lastCheckDate: lastCheckDate, now: now) {
            return (.skippedRecentlyChecked, resolvedFallbackReleaseInfo())
        }

        // Even on manual click, respect an active GitHub API rate-limit window instead of hammering 403/429
        if force,
           cache.lastFailureKind == "rateLimit",
           let backoffUntil = cache.backoffUntilDate,
           now < backoffUntil {
            return (.rateLimited(retryAfter: backoffUntil), resolvedFallbackReleaseInfo())
        }

        cache.lastAttemptDate = now
        let userAgent = "MacRay/\(currentVersion.rawString)"

        do {
            let http = try await httpClient.fetch(
                url: releaseAPIURL,
                etag: cache.etag,
                userAgent: userAgent
            )

            if http.statusCode == 304 {
                cache.lastSuccessfulCheckDate = now
                cache.backoffUntilDate = nil
                cache.lastFailureKind = nil
                persistCache()
                if let cached = cache.cachedRelease {
                    let result = Self.evaluateReleaseInfo(cached, currentVersion: currentVersion)
                    return (result, cached)
                }
                if cache.noReleasesPublished == true {
                    return (.noReleasesPublished(currentVersion: currentVersion.rawString), nil)
                }
                return (.upToDate(currentVersion: currentVersion.rawString), nil)
            }

            if http.statusCode == 404 {
                cache.lastSuccessfulCheckDate = now
                cache.backoffUntilDate = nil
                cache.lastFailureKind = nil
                cache.cachedRelease = nil
                cache.noReleasesPublished = true
                persistCache()
                return (.noReleasesPublished(currentVersion: currentVersion.rawString), nil)
            }

            if http.statusCode == 403 || http.statusCode == 429 {
                let retryUntil = Self.computeRateLimitBackoffDate(from: http, now: now)
                cache.backoffUntilDate = retryUntil
                cache.lastFailureKind = "rateLimit"
                persistCache()
                return (.rateLimited(retryAfter: retryUntil), resolvedFallbackReleaseInfo())
            }

            guard (200..<300).contains(http.statusCode) else {
                cache.backoffUntilDate = now.addingTimeInterval(Self.transientFailureBackoffSeconds)
                cache.lastFailureKind = "http"
                persistCache()
                return (.failed("GitHub API HTTP \(http.statusCode)"), resolvedFallbackReleaseInfo())
            }

            let result = Self.evaluateReleasePayload(data: http.data, currentVersion: currentVersion)
            let parsedInfo = Self.parseReleaseInfo(from: http.data)
            if let etag = http.headerValue(for: "ETag"), !etag.isEmpty {
                cache.etag = etag
            }
            cache.lastSuccessfulCheckDate = now
            cache.backoffUntilDate = nil
            cache.lastFailureKind = nil
            cache.cachedRelease = parsedInfo
            if case .noReleasesPublished = result {
                cache.noReleasesPublished = true
            } else {
                cache.noReleasesPublished = false
            }
            persistCache()
            return (result, parsedInfo)
        } catch {
            cache.backoffUntilDate = now.addingTimeInterval(Self.transientFailureBackoffSeconds)
            cache.lastFailureKind = "network"
            persistCache()
            return (.failed(error.localizedDescription), resolvedFallbackReleaseInfo())
        }
    }

    public static func computeRateLimitBackoffDate(from response: UpdateHTTPResponse, now: Date = Date()) -> Date {
        if let resetRaw = response.headerValue(for: "X-RateLimit-Reset")?.trimmingCharacters(in: .whitespacesAndNewlines),
           let epoch = TimeInterval(resetRaw) {
            let resetDate = Date(timeIntervalSince1970: epoch)
            let delta = resetDate.timeIntervalSince(now)
            if delta > 0 {
                let clamped = min(max(delta, minRateLimitBackoffSeconds), maxRateLimitBackoffSeconds)
                return now.addingTimeInterval(clamped)
            }
        }
        if let retryRaw = response.headerValue(for: "Retry-After")?.trimmingCharacters(in: .whitespacesAndNewlines),
           let retrySecs = TimeInterval(retryRaw), retrySecs > 0 {
            let clamped = min(max(retrySecs, minRateLimitBackoffSeconds), maxRateLimitBackoffSeconds)
            return now.addingTimeInterval(clamped)
        }
        return now.addingTimeInterval(defaultRateLimitBackoffSeconds)
    }

    public static func evaluateReleaseInfo(
        _ info: ReleaseInfo,
        currentVersion: SemanticVersion
    ) -> UpdateCheckResult {
        let remoteVersion = SemanticVersion(info.versionString)
        guard remoteVersion > currentVersion else {
            return .upToDate(currentVersion: currentVersion.rawString)
        }
        return .updateAvailable(info)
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
