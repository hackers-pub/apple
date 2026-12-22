import Foundation

/// Tells a fresh install from an update. Keychain items outlive the app, so without this a reinstalled
/// app would resume the old session.
///
/// It looks only at whether files exist. Their contents are unreadable until the device is first
/// unlocked after a restart, and the app can be launched before that.
struct InstallationRecord: Sendable {
    /// Exists once an install has settled whether to keep the Keychain.
    private let settledFile: URL
    /// Exists while a fresh install still has to clear the Keychain.
    private let pendingFile: URL
    /// What versions without this record leave behind.
    private let earlierVersionFiles: [URL]

    init(directory: URL, earlierVersionFiles: [URL]) {
        settledFile = directory.appending(path: "installation-settled")
        pendingFile = directory.appending(path: "installation-pending")
        self.earlierVersionFiles = earlierVersionFiles
    }

    static var app: InstallationRecord {
        InstallationRecord(
            directory: URL.applicationSupportDirectory.appending(path: "HackersPub"),
            earlierVersionFiles: appFilesOfEarlierVersions
        )
    }

    static var appFilesOfEarlierVersions: [URL] {
        let bundleID = Bundle.main.bundleIdentifier ?? "pub.hackers.HackersPub"
        let configuration = ApolloCacheConfiguration.app
        let caches = [configuration.fileURL, configuration.legacyFileURL].compactMap(\.self)
        return caches + [URL.libraryDirectory.appending(path: "Preferences/\(bundleID).plist")]
    }

    /// Call this at launch before anything creates a file or stores a setting.
    func needsCredentialReset() -> Bool {
        if exists(settledFile) { return false }
        if exists(pendingFile) { return true }
        guard !earlierVersionFiles.contains(where: exists) else {
            create(settledFile)
            return false
        }
        create(pendingFile)
        return true
    }

    /// Call this once the Keychain holds nothing from an earlier install.
    func finishCredentialReset() {
        create(settledFile)
        try? FileManager.default.removeItem(at: pendingFile)
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    private func create(_ url: URL) {
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        FileManager.default.createFile(atPath: url.path, contents: nil)
    }
}
