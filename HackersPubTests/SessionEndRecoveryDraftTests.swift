import Foundation
@testable import HackersPub
import Testing

/// Unsaved writing goes when the person gives the account up, and never otherwise.
@MainActor
struct SessionEndRecoveryDraftTests {
    private let viewerQuery = "ViewerQuery"

    @Test func signingOutDeletesUnsavedWriting() async {
        let device = await AuthTestDevice(token: "alice-token")
        await device.leaveDrafts()
        device.server.reply(to: viewerQuery, AuthTestServer.viewer())
        let manager = device.launch()
        await manager.loadSession()

        await manager.signOut()

        #expect(await !device.hasDraft(of: "account-1"))
        #expect(await device.hasDraft(of: "account-2"))
    }

    @Test func deletingTheAccountDeletesUnsavedWriting() async {
        let device = await AuthTestDevice(token: "alice-token")
        await device.leaveDrafts()
        device.server.reply(to: viewerQuery, AuthTestServer.viewer())
        let manager = device.launch()
        await manager.loadSession()

        await manager.finishAccountDeletion(sessionToken: "alice-token")

        #expect(!manager.isAuthenticated)
        #expect(await !device.hasDraft(of: "account-1"))
    }

    @Test(arguments: [
        AuthTestServer.Reply.json(#"{"data": {"viewer": null}}"#),
        .json("Unauthorized", status: 401)
    ])
    func anExpiredSessionKeepsUnsavedWriting(reply: AuthTestServer.Reply) async {
        let device = await AuthTestDevice(token: "alice-token")
        await device.leaveDrafts()
        device.identities.save(.alice, token: "alice-token")
        device.server.reply(to: viewerQuery, reply)
        let manager = device.launch()

        await manager.loadSession()

        #expect(!manager.isAuthenticated)
        #expect(device.purgedAccounts == [.alice])
        #expect(await device.hasDraft(of: "account-1"))
    }

    @Test func switchingAccountsKeepsUnsavedWriting() async throws {
        let device = await AuthTestDevice(token: "alice-token")
        await device.leaveDrafts()
        device.server.reply(
            to: viewerQuery,
            AuthTestServer.viewer(),
            AuthTestServer.viewer(id: "account-2", username: "bob")
        )
        let manager = device.launch()
        await manager.loadSession()

        try await manager.persistAndInstallSession("bob-token")

        #expect(manager.accountIdentity?.username == "bob")
        #expect(device.purgedAccounts == [.alice])
        #expect(await device.hasDraft(of: "account-1"))
        #expect(await device.hasDraft(of: "account-2"))
    }

    /// The app may quit before or after the credential is gone.
    @Test(arguments: ["alice-token", nil], [SessionEndReason.signedOut, .accountDeleted, .expired, nil])
    func aRelaunchKnowsWhyTheSessionEnded(leftover: String?, reason: SessionEndReason?) async {
        let device = await AuthTestDevice(token: leftover)
        await device.leaveDrafts()
        device.identities.save(.alice, token: "alice-token")
        await device.invalidations.markPending(SessionInvalidationMarker(token: "alice-token", reason: reason))
        let manager = device.launch()

        await manager.loadSession()

        #expect(!manager.isAuthenticated)
        #expect(device.purgedAccounts == [.alice])
        let isKept = await device.hasDraft(of: "account-1")
        #expect(isKept == (reason == .expired || reason == nil))
    }

    @Test func theNextSignInFinishesAnInterruptedSignOut() async throws {
        let device = await AuthTestDevice(token: nil)
        await device.leaveDrafts()
        device.identities.save(.alice, token: "alice-token")
        await device.invalidations.markPending(SessionInvalidationMarker(token: "alice-token", reason: .signedOut))
        let manager = device.launch()

        try await manager.persistAndInstallSession("bob-token")

        #expect(await !device.hasDraft(of: "account-1"))
        #expect(await device.hasDraft(of: "account-2"))
    }

    /// The server can reject the session at the moment the person signs out.
    @Test func aRejectionDuringSignOutDoesNotKeepUnsavedWriting() async {
        let device = await AuthTestDevice(token: "alice-token")
        await device.leaveDrafts()
        device.server.reply(to: viewerQuery, AuthTestServer.viewer())
        let manager = device.launch()
        await manager.loadSession()

        await device.invalidations.suspendFollowingMark()
        let signOut = Task { await manager.signOut() }
        await device.invalidations.waitForSuspendedMark()
        await manager.invalidateLocalSession()
        await device.invalidations.releaseSuspendedMark()
        await signOut.value

        #expect(await !device.hasDraft(of: "account-1"))
    }

    @Test func aSessionThatWasReplacedDoesNotEndWithTheDeletedAccount() async {
        let device = await AuthTestDevice(token: "bob-token")
        let manager = device.launch()
        await manager.loadSession()

        await manager.finishAccountDeletion(sessionToken: "alice-token")

        #expect(manager.sessionToken == "bob-token")
    }
}

struct SessionInvalidationMarkerStorageTests {
    private let suiteName = "SessionInvalidationMarkerStorageTests-\(UUID().uuidString)"

    /// Every launch opens the settings anew.
    private func store() throws -> UserDefaultsSessionInvalidationStore {
        try UserDefaultsSessionInvalidationStore(defaults: #require(UserDefaults(suiteName: suiteName)))
    }

    @Test(arguments: [SessionEndReason.signedOut, .accountDeleted, .expired])
    func theReasonSurvivesARelaunch(reason: SessionEndReason) async throws {
        defer { UserDefaults.standard.removePersistentDomain(forName: suiteName) }
        let marker = SessionInvalidationMarker(token: "token", reason: reason)
        try await store().markPending(marker)

        #expect(try await store().pendingMarker() == marker)

        let unexplained = SessionInvalidationMarker(token: "token")
        try await store().markPending(unexplained)
        #expect(try await store().pendingMarker() == unexplained)

        try await store().clearPending(unexplained)
        #expect(try await store().pendingMarker() == nil)
    }

    /// The released version wrote only these two values.
    @Test func aMarkerOfTheReleasedVersionIsRead() async throws {
        defer { UserDefaults.standard.removePersistentDomain(forName: suiteName) }
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.set("5B2F0C39-3E0B-4B0B-9D8E-6B0E2C1D9A11", forKey: "auth.sessionInvalidationMarkerID")
        defaults.set(
            SessionInvalidationMarker.fingerprint(for: "token"),
            forKey: "auth.sessionInvalidationMarkerFingerprint"
        )

        let marker = try #require(await store().pendingMarker())
        #expect(marker.matches(token: "token"))
        #expect(marker.reason == nil)

        try await store().clearPending(marker)
        #expect(try await store().pendingMarker() == nil)
    }

    @Test func theOldestFlagIsStillRead() async throws {
        defer { UserDefaults.standard.removePersistentDomain(forName: suiteName) }
        try #require(UserDefaults(suiteName: suiteName)).set(true, forKey: "auth.sessionInvalidationPending")

        let marker = try #require(await store().pendingMarker())
        #expect(marker.isLegacy)
        #expect(marker.reason == nil)
    }
}
