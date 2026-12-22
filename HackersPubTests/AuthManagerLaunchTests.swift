import Foundation
@testable import HackersPub
import Testing

@MainActor
struct AuthManagerLaunchTests {
    private let viewerQuery = "ViewerQuery"

    @Test func theAppIsUsableWhileTheNetworkStalls() async {
        let device = await AuthTestDevice(token: "alice-token")
        device.identities.save(.alice, token: "alice-token")
        device.server.reply(to: viewerQuery, .stall)
        let manager = device.launch()

        let load = Task { await manager.loadSession() }
        await device.server.waitForRequest(viewerQuery)

        #expect(!manager.isLoading)
        #expect(manager.isAuthenticated)
        #expect(manager.currentAccount == nil)
        #expect(manager.accountIdentity == .alice)
        #expect(currentNotificationReadSession(for: manager)?.accountID == "account-1")
        #expect(device.server.requests(viewerQuery).first?.timeout == 15)

        device.server.failStalledRequests()
        await load.value
        #expect(manager.isAuthenticated)
    }

    @Test func anotherSessionsIdentityIsNeverShown() async {
        let device = await AuthTestDevice(token: "bob-token")
        device.identities.save(.alice, token: "alice-token")
        let manager = device.launch()

        await manager.loadSession()

        #expect(manager.isAuthenticated)
        #expect(manager.accountIdentity == nil)
    }

    @Test func becomingActiveRecoversTheAccountAfterAFailedLaunch() async {
        let device = await AuthTestDevice(token: "alice-token")
        device.server.reply(to: viewerQuery, .failure(.timedOut), AuthTestServer.viewer())
        let manager = device.launch()

        await manager.loadSession()
        #expect(manager.isAuthenticated)
        #expect(manager.accountIdentity == nil)

        await manager.retryPendingSessionLoad()
        #expect(manager.currentAccount?.id == "account-1")
        // The next launch knows the account at once.
        #expect(device.identities.identity(
            tokenFingerprint: SessionInvalidationMarker.fingerprint(for: "alice-token")
        ) == .alice)

        await manager.retryPendingSessionLoad()
        #expect(device.server.requests(viewerQuery).count == 2)
    }

    @Test func aReturningConnectionRecoversTheAccount() async {
        let device = await AuthTestDevice(token: "alice-token")
        device.server.reply(to: viewerQuery, .failure(.notConnectedToInternet), AuthTestServer.viewer())
        let manager = device.launch()
        await manager.loadSession()

        let (statuses, continuation) = AsyncStream.makeStream(of: Bool.self)
        for status in [true, true, false] { continuation.yield(status) }
        continuation.finish()
        await manager.observeConnectivity(statuses)
        #expect(manager.currentAccount == nil)

        let (later, laterContinuation) = AsyncStream.makeStream(of: Bool.self)
        for status in [false, true] { laterContinuation.yield(status) }
        laterContinuation.finish()
        await manager.observeConnectivity(later)
        #expect(manager.currentAccount?.id == "account-1")
    }

    @Test func aConnectionThatReturnsDuringADoomedRequestIsNotForgotten() async {
        let device = await AuthTestDevice(token: "alice-token")
        device.server.reply(to: viewerQuery, .stall, AuthTestServer.viewer())
        let manager = device.launch()
        let load = Task { await manager.loadSession() }
        await device.server.waitForRequest(viewerQuery)

        await manager.retryViewerIfNeeded()
        device.server.failStalledRequests()
        await load.value

        #expect(manager.currentAccount?.id == "account-1")
        #expect(device.server.requests(viewerQuery).count == 2)
    }

    @Test(arguments: [
        AuthTestServer.Reply.json(#"{"data": {"viewer": null}}"#),
        .json("Unauthorized", status: 401)
    ])
    func anExpiredSessionSignsOutAndPurges(reply: AuthTestServer.Reply) async {
        let device = await AuthTestDevice(token: "alice-token")
        device.identities.save(.alice, token: "alice-token")
        device.server.reply(to: viewerQuery, reply)
        let manager = device.launch()

        await manager.loadSession()

        #expect(!manager.isAuthenticated)
        #expect(manager.accountIdentity == nil)
        #expect(await device.credentials.value(for: "sessionToken") == nil)
        #expect(device.purgedAccounts == [.alice])
    }

    @Test(arguments: [
        AuthTestServer.Reply.json("<html>Blocked</html>", status: 403),
        .json("Busy", status: 503),
        .json(#"{"data": {"viewer": null}, "errors": [{"message": "Internal error"}]}"#)
    ])
    func otherFailuresKeepTheSession(reply: AuthTestServer.Reply) async {
        let device = await AuthTestDevice(token: "alice-token")
        device.identities.save(.alice, token: "alice-token")
        device.server.reply(to: viewerQuery, reply)
        let manager = device.launch()

        await manager.loadSession()

        #expect(manager.isAuthenticated)
        #expect(manager.accountIdentity == .alice)
        #expect(await device.credentials.value(for: "sessionToken") == "alice-token")
        #expect(device.purgedAccounts.isEmpty)
    }
}

@MainActor
struct AuthManagerSignOutTests {
    private let revocation = "RevokeSessionMutation"

    @Test func theSessionEndsHereBeforeTheServerIsTold() async {
        let device = await AuthTestDevice(token: "alice-token")
        device.identities.save(.alice, token: "alice-token")
        device.server.reply(to: revocation, .stall)
        let manager = device.launch()
        await manager.loadSession()

        let signOut = Task { await manager.signOut() }
        await device.server.waitForRequest(revocation)

        #expect(!manager.isAuthenticated)
        #expect(await device.credentials.value(for: "sessionToken") == nil)
        #expect(device.purgedAccounts == [.alice])
        #expect(device.server.requests(revocation).first?.authorization == "Bearer alice-token")

        // Quitting now leaves nobody signed in.
        let relaunched = device.launch()
        await relaunched.loadSession()
        #expect(!relaunched.isAuthenticated)

        device.server.failStalledRequests()
        await signOut.value
    }

    /// The app may quit after the credential is gone but before the rest is, or even before that.
    @Test(arguments: ["alice-token", nil])
    func aRelaunchFinishesAnInterruptedSignOutForTheRightAccount(leftover: String?) async {
        let device = await AuthTestDevice(token: leftover)
        device.identities.save(.alice, token: "alice-token")
        await device.invalidations.markPending(SessionInvalidationMarker(token: "alice-token"))

        let manager = device.launch()
        await manager.loadSession()

        #expect(!manager.isAuthenticated)
        #expect(device.purgedAccounts == [.alice])
        #expect(await device.credentials.value(for: "sessionToken") == nil)
        #expect(await device.invalidations.pendingMarker() == nil)

        await device.launch().loadSession()
        #expect(device.purgedAccounts.count == 1)
    }

    @Test func theAccountIsGoneAsSoonAsSignOutStarts() async {
        let device = await AuthTestDevice(token: "alice-token")
        device.server.reply(to: "ViewerQuery", AuthTestServer.viewer())
        let manager = device.launch()
        await manager.loadSession()
        #expect(manager.accountIdentity == .alice)

        // Stop at the first thing sign-out does.
        await device.invalidations.suspendFollowingMark()
        let signOut = Task { await manager.signOut() }
        await device.invalidations.waitForSuspendedMark()
        #expect(manager.accountIdentity == nil)
        #expect(currentNotificationReadSession(for: manager) == nil)

        await device.invalidations.releaseSuspendedMark()
        await signOut.value
        #expect(manager.accountIdentity == nil)
        // The cleanup still knows whose data to erase.
        #expect(device.purgedAccounts == [.alice])
    }

    @Test func thePreviousAccountIsNeverShownDuringASwitch() async throws {
        let device = await AuthTestDevice(token: "alice-token")
        device.server.reply(to: "ViewerQuery", AuthTestServer.viewer(), .stall)
        let manager = device.launch()
        await manager.loadSession()

        await device.credentials.suspendFollowingSave()
        let signIn = Task { try await manager.persistAndInstallSession("bob-token") }
        await device.credentials.waitForSuspendedSave()
        #expect(manager.accountIdentity == nil)

        await device.credentials.releaseSuspendedSave()
        await device.server.waitForRequest("ViewerQuery", count: 2)
        #expect(manager.sessionToken == "bob-token")
        #expect(manager.accountIdentity == nil)
        #expect(manager.currentAccount == nil)

        device.server.reply(to: "ViewerQuery", AuthTestServer.viewer(id: "account-2", username: "bob"))
        device.server.failStalledRequests()
        try await signIn.value
        await manager.retryViewerIfNeeded()
        #expect(manager.accountIdentity?.username == "bob")
    }

    @Test func thePushTargetIsRemovedEvenThoughTheDeviceHasForgottenIt() async {
        let registrar = FakePushRegistrar()
        await registrar.setLiveToken("alice-token")
        let store = InMemoryPushRecordStore()
        store.save(PushRegistrationRecord(
            token: "abcd",
            environment: .sandbox,
            accountID: "account-1",
            sessionFingerprint: PushNotificationCoordinator.sessionFingerprint("alice-token"),
            registeredAt: .now
        ))
        let push = PushNotificationCoordinator(
            registrar: registrar,
            center: FakePushNotificationCenter(),
            remoteRegistration: FakePushRemoteRegistration(),
            recordStore: store,
            environment: { .sandbox }
        )
        let device = await AuthTestDevice(token: "alice-token")
        let manager = device.launch(pushLifecycle: push)
        await manager.loadSession()

        await manager.signOut()

        #expect(store.record == nil)
        #expect(await registrar.unregistered == ["abcd"])
    }
}
