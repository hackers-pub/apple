import Foundation
@testable import HackersPub
import Testing

@MainActor
struct InstallationRecordTests {
    private let container = URL.temporaryDirectory.appending(path: UUID().uuidString)

    private var preferences: URL {
        container.appending(path: "Preferences.plist")
    }

    /// Each launch reads the record anew.
    private var record: InstallationRecord {
        InstallationRecord(
            directory: container.appending(path: "Support"),
            earlierVersionFiles: [container.appending(path: "apollo.sqlite"), preferences]
        )
    }

    private func leaveFile(_ url: URL) throws {
        try FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)
        try Data().write(to: url)
    }

    @Test func aFreshInstallClearsTheLeftoverSessionOnce() async throws {
        defer { try? FileManager.default.removeItem(at: container) }
        let device = await AuthTestDevice(token: "leftover")
        #expect(record.needsCredentialReset())

        let manager = device.launch(pendingCredentialReset: record)
        await manager.loadSession()

        #expect(!manager.isAuthenticated)
        #expect(await device.credentials.value(for: "sessionToken") == nil)

        // Later launches find settings, and keep the next session.
        try leaveFile(preferences)
        #expect(!record.needsCredentialReset())
    }

    @Test func anUpdateStaysSignedIn() async throws {
        defer { try? FileManager.default.removeItem(at: container) }
        try leaveFile(preferences)

        #expect(!record.needsCredentialReset())
        // The decision stands even if those files disappear.
        try FileManager.default.removeItem(at: preferences)
        #expect(!record.needsCredentialReset())
    }

    @Test(arguments: ["apollo.sqlite", "Preferences.plist"])
    func anUpdateKeepsTheSessionOfTheEarlierVersion(leftover: String) async throws {
        defer { try? FileManager.default.removeItem(at: container) }
        try leaveFile(container.appending(path: leftover))
        let device = await AuthTestDevice(token: "alice-token")

        for _ in 1 ... 2 {
            let manager = device.launch(pendingCredentialReset: record.needsCredentialReset() ? record : nil)
            await manager.loadSession()
            #expect(manager.isAuthenticated)
            #expect(await device.credentials.value(for: "sessionToken") == "alice-token")
        }
    }

    /// The released version kept its cache and settings here.
    @Test func theAppLooksWhereTheReleasedVersionLeftItsFiles() async {
        let files = InstallationRecord.appFilesOfEarlierVersions.map(\.standardizedFileURL.path)
        #expect(files.contains(
            URL.cachesDirectory.appending(path: "ApolloCache/apollo_cache.sqlite").standardizedFileURL.path
        ))
        #expect(files.contains(
            URL.documentsDirectory.appending(path: "apollo_cache.sqlite").standardizedFileURL.path
        ))

        let key = "InstallationRecordTests"
        UserDefaults.standard.set(true, forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }
        await expectEventually { files.contains { $0.hasSuffix(".plist") && FileManager.default.fileExists(atPath: $0) } }
    }

    @Test func aResetThatFailedIsRepeatedAtTheNextLaunch() async throws {
        defer { try? FileManager.default.removeItem(at: container) }
        #expect(record.needsCredentialReset())
        let credentials = TestSessionCredentialStore(values: ["sessionToken": "leftover"])
        let manager = AuthManager(
            client: AuthTestServer().makeClient { nil },
            sessionCredentialStore: credentials,
            sessionInvalidationStore: TestSessionInvalidationStore(),
            pendingCredentialReset: record
        )

        await manager.loadSession()

        #expect(!manager.isAuthenticated)
        try leaveFile(preferences)
        #expect(record.needsCredentialReset())
    }

    @Test func signingInSettlesAFailedReset() async throws {
        defer { try? FileManager.default.removeItem(at: container) }
        #expect(record.needsCredentialReset())
        let device = await AuthTestDevice(token: "leftover")
        let manager = device.launch(pendingCredentialReset: record)

        try await manager.persistAndInstallSession("new-token")

        #expect(!record.needsCredentialReset())
    }
}
