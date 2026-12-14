import Foundation

/// Central configuration for GitHub Releases update checks.
/// Edit `githubOwner` / `githubRepo` if you host MacRay under another repository.
public enum AppUpdateConfig {
    public static let githubOwner: String = "KingKemal"
    public static let githubRepo: String = "MacRay"
    public static let currentVersion: String = (Bundle.main.bundleIdentifier == "com.kingkemal.macray" ? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String : nil) ?? "2.3.21"
    public static let currentBuild: String = (Bundle.main.bundleIdentifier == "com.kingkemal.macray" ? Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String : nil) ?? "46"

    public static var latestReleaseAPIURL: URL {
        URL(string: "https://api.github.com/repos/\(githubOwner)/\(githubRepo)/releases/latest")!
    }

    public static var releasesPageURL: URL {
        URL(string: "https://github.com/\(githubOwner)/\(githubRepo)/releases")!
    }

    public static var repositoryURL: URL {
        URL(string: "https://github.com/\(githubOwner)/\(githubRepo)")!
    }
}
