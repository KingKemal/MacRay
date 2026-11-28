import Foundation

public enum SelfUpdatePhase: Equatable, Sendable {
    case idle
    case downloading(progress: Double)
    case mounting
    case verifying
    case installing
    case failed(String)

    public var isBusy: Bool {
        switch self {
        case .downloading, .mounting, .verifying, .installing:
            return true
        case .idle, .failed:
            return false
        }
    }
}

public enum SelfUpdateError: Error, LocalizedError, Sendable {
    case downloadFailed(String)
    case mountFailed(String)
    case appNotFoundInDMG
    case bundleIdentifierMismatch(expected: String, actual: String?)
    case destinationNotWritable(dmgURL: URL, targetPath: String)
    case stagingFailed(String)

    public var errorDescription: String? {
        switch self {
        case .downloadFailed(let detail):
            return "Не удалось скачать обновление: \(detail)"
        case .mountFailed(let detail):
            return "Не удалось смонтировать образ MacRay.dmg: \(detail)"
        case .appNotFoundInDMG:
            return "В образе MacRay.dmg не найден файл MacRay.app"
        case .bundleIdentifierMismatch(let expected, let actual):
            return "Несовпадение Bundle ID (\(actual ?? "nil"), ожидалось \(expected))"
        case .destinationNotWritable(_, let targetPath):
            return "Нет прав на запись в \(targetPath) — образ сохранён в Загрузки"
        case .stagingFailed(let detail):
            return "Ошибка подготовки обновления: \(detail)"
        }
    }
}

/// Seamless 1-click in-app self-updater for MacRay:
/// 1. Downloads `MacRay.dmg` with live progress (`URLSessionDownloadDelegate`).
/// 2. Silently mounts the DMG via `hdiutil attach -nobrowse -quiet -plist`.
/// 3. Verifies `CFBundleIdentifier == "com.kingkemal.macray"`.
/// 4. Stages `MacRay.app`, cleanly detaches the DMG, and spawns a detached `/bin/sh` helper
///    that waits for this PID to exit, atomically swaps the bundle, clears quarantine, and relaunches.
public actor SelfUpdateInstaller {
    public init() {}

    /// Pure parser for `hdiutil attach -plist` output (unit-testable offline).
    public static func parseMountPoint(fromHdiutilPlist data: Data) -> String? {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]] else {
            return nil
        }
        for entity in entities {
            if let mountPoint = entity["mount-point"] as? String, !mountPoint.isEmpty {
                return mountPoint
            }
        }
        return nil
    }

    /// Resolves the target `.app` installation path (prefers currently running `.app` if writable, else `/Applications/MacRay.app`).
    public static func resolveInstallDestination(
        currentAppURL: URL = Bundle.main.bundleURL,
        fileManager: FileManager = .default
    ) -> URL? {
        let runningPath = currentAppURL.standardizedFileURL
        if runningPath.pathExtension == "app" {
            let parent = runningPath.deletingLastPathComponent()
            if fileManager.isWritableFile(atPath: parent.path),
               !runningPath.path.hasPrefix("/Volumes/"),
               !runningPath.path.contains("/AppTranslocation/") {
                return runningPath
            }
        }
        let applicationsURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        if fileManager.isWritableFile(atPath: applicationsURL.path) {
            return applicationsURL.appendingPathComponent("MacRay.app", isDirectory: true)
        }
        return nil
    }

    /// Downloads, mounts, verifies, stages, and schedules atomic self-replacement of `MacRay.app`.
    /// Returns the path of the updated bundle upon launching the detached updater script;
    /// the caller should immediately terminate the running app (`NSApp.terminate(nil)`).
    public func downloadAndPrepareInstall(
        from dmgURL: URL,
        expectedBundleID: String = "com.kingkemal.macray",
        currentAppURL: URL = Bundle.main.bundleURL,
        currentPID: Int32 = ProcessInfo.processInfo.processIdentifier,
        onPhase: @escaping @Sendable (SelfUpdatePhase) async -> Void
    ) async throws -> URL {
        let fm = FileManager.default
        let workDir = fm.temporaryDirectory.appendingPathComponent("MacRayUpdate-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: workDir, withIntermediateDirectories: true)
        let localDMG = workDir.appendingPathComponent("MacRay.dmg")

        await onPhase(.downloading(progress: 0.02))
        let downloadedTemp = try await downloadWithProgress(from: dmgURL) { fraction in
            Task { await onPhase(.downloading(progress: fraction)) }
        }
        if fm.fileExists(atPath: localDMG.path) {
            try? fm.removeItem(at: localDMG)
        }
        try fm.moveItem(at: downloadedTemp, to: localDMG)

        guard let targetAppURL = Self.resolveInstallDestination(currentAppURL: currentAppURL, fileManager: fm) else {
            throw SelfUpdateError.destinationNotWritable(dmgURL: localDMG, targetPath: "/Applications/MacRay.app")
        }

        await onPhase(.mounting)
        let mountPoint = try mountDMG(at: localDMG)
        defer {
            detachDMG(mountPoint: mountPoint)
        }

        await onPhase(.verifying)
        let mountURL = URL(fileURLWithPath: mountPoint, isDirectory: true)
        let mountedAppURL = mountURL.appendingPathComponent("MacRay.app", isDirectory: true)
        guard fm.fileExists(atPath: mountedAppURL.path) else {
            throw SelfUpdateError.appNotFoundInDMG
        }

        let infoPlistURL = mountedAppURL.appendingPathComponent("Contents/Info.plist")
        let plistData = try Data(contentsOf: infoPlistURL)
        let plist = try PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
        let actualBundleID = plist?["CFBundleIdentifier"] as? String
        guard actualBundleID == expectedBundleID else {
            throw SelfUpdateError.bundleIdentifierMismatch(expected: expectedBundleID, actual: actualBundleID)
        }

        let stagedDir = workDir.appendingPathComponent("staged", isDirectory: true)
        try fm.createDirectory(at: stagedDir, withIntermediateDirectories: true)
        let stagedAppURL = stagedDir.appendingPathComponent("MacRay.app", isDirectory: true)
        do {
            try fm.copyItem(at: mountedAppURL, to: stagedAppURL)
        } catch {
            throw SelfUpdateError.stagingFailed(error.localizedDescription)
        }

        await onPhase(.installing)
        try spawnDetachedInstallerScript(
            pid: currentPID,
            stagedAppURL: stagedAppURL,
            targetAppURL: targetAppURL,
            workDir: workDir
        )
        return targetAppURL
    }

    private func downloadWithProgress(
        from url: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let delegate = DownloadProgressDelegate(onProgress: onProgress, continuation: continuation)
            let config = URLSessionConfiguration.ephemeral
            config.waitsForConnectivity = false
            let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
            delegate.attachSession(session)
            let task = session.downloadTask(with: url)
            task.resume()
        }
    }

    private func mountDMG(at dmgURL: URL) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments = ["attach", dmgURL.path, "-nobrowse", "-quiet", "-plist"]
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        try process.run()
        process.waitUntilExit()

        let outData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        guard process.terminationStatus == 0,
              let mountPoint = Self.parseMountPoint(fromHdiutilPlist: outData) else {
            let errText = String(data: stderrPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "exit \(process.terminationStatus)"
            throw SelfUpdateError.mountFailed(errText.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return mountPoint
    }

    private func detachDMG(mountPoint: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments = ["detach", mountPoint, "-force", "-quiet"]
        try? process.run()
        process.waitUntilExit()
    }

    private func spawnDetachedInstallerScript(
        pid: Int32,
        stagedAppURL: URL,
        targetAppURL: URL,
        workDir: URL
    ) throws {
        let scriptURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("macray-self-update-\(UUID().uuidString).sh")
        let script = """
        #!/bin/sh
        PID="$1"
        STAGED_APP="$2"
        TARGET_APP="$3"
        WORK_DIR="$4"

        WAIT_COUNT=0
        while kill -0 "$PID" 2>/dev/null; do
            sleep 0.2
            WAIT_COUNT=$((WAIT_COUNT + 1))
            if [ "$WAIT_COUNT" -ge 100 ]; then
                break
            fi
        done

        /bin/rm -rf "$TARGET_APP"
        /bin/mv "$STAGED_APP" "$TARGET_APP"
        /usr/bin/xattr -cr "$TARGET_APP" 2>/dev/null || true
        /usr/bin/open -n "$TARGET_APP"
        /bin/rm -rf "$WORK_DIR" "$0"
        """
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let launcher = Process()
        launcher.executableURL = URL(fileURLWithPath: "/bin/sh")
        launcher.arguments = [
            scriptURL.path,
            String(pid),
            stagedAppURL.path,
            targetAppURL.path,
            workDir.path,
        ]
        launcher.standardOutput = FileHandle.nullDevice
        launcher.standardError = FileHandle.nullDevice
        try launcher.run()
    }
}

private final class DownloadProgressDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (Double) -> Void
    private var continuation: CheckedContinuation<URL, Error>?
    private var session: URLSession?
    private let lock = NSLock()

    init(
        onProgress: @escaping @Sendable (Double) -> Void,
        continuation: CheckedContinuation<URL, Error>
    ) {
        self.onProgress = onProgress
        self.continuation = continuation
    }

    func attachSession(_ session: URLSession) {
        lock.lock()
        self.session = session
        lock.unlock()
    }

    private func finish(with result: Result<URL, Error>) {
        lock.lock()
        let cont = continuation
        continuation = nil
        let activeSession = session
        session = nil
        lock.unlock()

        activeSession?.finishTasksAndInvalidate()
        switch result {
        case .success(let url):
            cont?.resume(returning: url)
        case .failure(let err):
            cont?.resume(throwing: err)
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        if totalBytesExpectedToWrite > 0 {
            let fraction = min(max(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite), 0.02), 0.99)
            onProgress(fraction)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            finish(with: .failure(SelfUpdateError.downloadFailed("HTTP \(http.statusCode)")))
            return
        }
        // Copy out of URLSession's ephemeral download path before delegate returns
        let safeTemp = FileManager.default.temporaryDirectory.appendingPathComponent("macray-dl-\(UUID().uuidString).dmg")
        do {
            try FileManager.default.copyItem(at: location, to: safeTemp)
            onProgress(1.0)
            finish(with: .success(safeTemp))
        } catch {
            finish(with: .failure(SelfUpdateError.downloadFailed(error.localizedDescription)))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            finish(with: .failure(SelfUpdateError.downloadFailed(error.localizedDescription)))
        }
    }
}
