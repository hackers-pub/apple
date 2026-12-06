import Foundation
@testable import HackersPub
import Testing
import UserNotifications

@MainActor
struct PushNotificationCoordinatorTests {
    private let sessionA = NotificationReadSession(accountID: "QWNjb3VudDph", sessionToken: "token-a")
    private let sessionA2 = NotificationReadSession(accountID: "QWNjb3VudDph", sessionToken: "token-a2")
    private let sessionB = NotificationReadSession(accountID: "QWNjb3VudDpi", sessionToken: "token-b")

    private let center = FakePushNotificationCenter()
    private let trigger = FakePushRemoteRegistration()
    private let store = InMemoryPushRecordStore()
    private let environment = PushTestEnvironment()
    private let registrar = FakePushRegistrar()

    private func makeCoordinator() -> PushNotificationCoordinator {
        let environment = environment
        return PushNotificationCoordinator(
            registrar: registrar,
            center: center,
            remoteRegistration: trigger,
            recordStore: store,
            environment: { environment.apnsEnvironment },
            now: { environment.now }
        )
    }

    private func signIn(_ coordinator: PushNotificationCoordinator, _ session: NotificationReadSession) async {
        await registrar.setLiveToken(session.sessionToken)
        await coordinator.sessionDidChange(session)
    }

    @Test func registersOnFirstTokenAndStoresOnlyAFingerprint() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        #expect(trigger.count == 1)
        #expect(coordinator.authorizationStatus == .authorized)
        #expect(await registrar.sent.isEmpty)

        await coordinator.didReceiveDeviceToken("ABCDEF01")

        #expect(await registrar.sent == [.init(token: "abcdef01", environment: .sandbox)])
        #expect(await registrar.unboundRequests == 0)
        let record = store.record
        #expect(record?.token == "abcdef01")
        #expect(record?.environment == .sandbox)
        #expect(record?.accountID == sessionA.accountID)
        #expect(record?.registeredAt == environment.now)
        #expect(record?.sessionFingerprint == PushNotificationCoordinator.sessionFingerprint("token-a"))
        #expect(record?.sessionFingerprint.count == 64)
        #expect(record?.sessionFingerprint.contains("token-a") == false)
    }

    @Test func doesNotReregisterAnUnchangedTargetWithin24Hours() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await coordinator.didReceiveDeviceToken("abcd")

        environment.now += 23 * 60 * 60
        await coordinator.appDidBecomeActive()
        await coordinator.didReceiveDeviceToken("abcd")
        await coordinator.sessionDidChange(sessionA)

        #expect(trigger.count == 2)
        #expect(await registrar.sent.count == 1)
        #expect(store.saveCount == 1)
    }

    @Test func reregistersAfter24Hours() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await coordinator.didReceiveDeviceToken("abcd")

        environment.now += 24 * 60 * 60
        await coordinator.appDidBecomeActive()

        #expect(await registrar.sent.count == 2)
        #expect(store.record?.registeredAt == environment.now)
    }

    @Test func reregistersWhenTheRecordIsFromTheFuture() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await coordinator.didReceiveDeviceToken("abcd")

        environment.now -= 60
        await coordinator.appDidBecomeActive()

        #expect(await registrar.sent.count == 2)
    }

    @Test func reregistersWhenTheTokenChanges() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await coordinator.didReceiveDeviceToken("abcd")
        await coordinator.didReceiveDeviceToken("ef01")

        #expect(await registrar.sent.map(\.token) == ["abcd", "ef01"])
        #expect(store.record?.token == "ef01")
    }

    @Test func reregistersWhenTheEnvironmentChanges() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await coordinator.didReceiveDeviceToken("abcd")

        environment.apnsEnvironment = .production
        await coordinator.appDidBecomeActive()

        #expect(await registrar.sent.map(\.environment) == [.sandbox, .production])
        #expect(store.record?.environment == .production)
    }

    @Test func reregistersWhenTheAccountChanges() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await coordinator.didReceiveDeviceToken("abcd")
        await signIn(coordinator, sessionB)

        #expect(await registrar.sent.count == 2)
        #expect(store.record?.accountID == sessionB.accountID)
    }

    @Test func reregistersWhenTheSessionChangesForTheSameAccount() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await coordinator.didReceiveDeviceToken("abcd")
        await signIn(coordinator, sessionA2)

        #expect(await registrar.sent.count == 2)
        #expect(store.record?.sessionFingerprint == PushNotificationCoordinator.sessionFingerprint("token-a2"))
    }

    @Test(arguments: [UNAuthorizationStatus.denied, .notDetermined])
    func withoutPermissionNothingIsRegistered(status: UNAuthorizationStatus) async {
        center.status = status
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await coordinator.didReceiveDeviceToken("abcd")
        await coordinator.appDidBecomeActive()

        #expect(trigger.count == 0)
        #expect(await registrar.sent.isEmpty)
        #expect(store.record == nil)
        #expect(coordinator.authorizationStatus == status)
    }

    @Test(arguments: [UNAuthorizationStatus.provisional, .ephemeral])
    func provisionalAndEphemeralPermissionRegister(status: UNAuthorizationStatus) async {
        center.status = status
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await coordinator.didReceiveDeviceToken("abcd")

        #expect(trigger.count == 1)
        #expect(await registrar.sent.count == 1)
    }

    @Test func grantingPermissionRegisters() async {
        center.status = .notDetermined
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        #expect(trigger.count == 0)

        let granted = await coordinator.requestAuthorization()

        #expect(granted)
        #expect(center.authorizationRequests == 1)
        #expect(coordinator.authorizationStatus == .authorized)
        #expect(trigger.count == 1)
    }

    @Test func signedOutDevicesDoNotRegister() async {
        let coordinator = makeCoordinator()
        await coordinator.appDidBecomeActive()
        await coordinator.didReceiveDeviceToken("abcd")
        await coordinator.sessionDidChange(nil)

        #expect(trigger.count == 0)
        #expect(await registrar.sent.isEmpty)
        #expect(store.record == nil)
    }

    @Test func aSessionChangeMidRequestRefusesTheRequestAndSavesNothing() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await registrar.setHoldsRequests(true)

        let registration = Task { @MainActor in await coordinator.didReceiveDeviceToken("abcd") }
        await registrar.waitForHeldRequests(1)
        // AuthManager switched to another session before the request reached the interceptor.
        await registrar.setLiveToken(sessionB.sessionToken)
        await registrar.releaseHeldRequests()
        await registration.value

        #expect(await registrar.sent.isEmpty)
        #expect(await registrar.refusedRequests == 1)
        #expect(store.record == nil)

        await registrar.setHoldsRequests(false)
        await coordinator.sessionDidChange(sessionB)
        #expect(await registrar.sent.count == 1)
        #expect(store.record?.accountID == sessionB.accountID)
    }

    @Test func signingOutWhileARequestIsInFlightDoesNotSaveTheRecord() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await registrar.setHoldsRequests(true)

        let registration = Task { @MainActor in await coordinator.didReceiveDeviceToken("abcd") }
        await registrar.waitForHeldRequests(1)
        await coordinator.sessionDidChange(nil)
        await registrar.releaseHeldRequests()
        await registration.value

        #expect(store.record == nil)
    }

    @Test func clearingLocalStateWhileARequestIsInFlightDoesNotResurrectTheRecord() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await registrar.setHoldsRequests(true)

        let registration = Task { @MainActor in await coordinator.didReceiveDeviceToken("abcd") }
        await registrar.waitForHeldRequests(1)
        await coordinator.clearLocalState()
        await registrar.releaseHeldRequests()
        await registration.value

        #expect(store.record == nil)
    }

    @Test func concurrentTriggersShareOneInFlightRegistration() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await registrar.setHoldsRequests(true)

        let first = Task { @MainActor in await coordinator.didReceiveDeviceToken("abcd") }
        await registrar.waitForHeldRequests(1)
        let second = Task { @MainActor in await coordinator.didReceiveDeviceToken("abcd") }
        let third = Task { @MainActor in await coordinator.appDidBecomeActive() }
        for _ in 0 ..< 20 { await Task.yield() }
        #expect(await registrar.heldCount() == 1)

        await registrar.releaseHeldRequests()
        await first.value
        await second.value
        await third.value

        #expect(await registrar.sent.count == 1)
        #expect(store.saveCount == 1)
    }

    @Test func aFailedRegistrationIsRetriedOnTheNextTrigger() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await registrar.setFailsRequests(true)
        await coordinator.didReceiveDeviceToken("abcd")
        #expect(store.record == nil)

        await registrar.setFailsRequests(false)
        await coordinator.appDidBecomeActive()
        #expect(await registrar.sent.count == 1)
        #expect(store.record != nil)
    }

    @Test func unregisterSendsTheDeviceTokenBoundToTheEndingSession() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await coordinator.didReceiveDeviceToken("abcd")

        await coordinator.unregisterCurrentDevice(sessionToken: "token-a", timeout: .seconds(5))
        #expect(await registrar.unregistered == ["abcd"])

        // A different live session refuses the request before it is sent.
        await coordinator.unregisterCurrentDevice(sessionToken: "token-stale", timeout: .seconds(5))
        #expect(await registrar.unregistered == ["abcd"])
        #expect(await registrar.refusedRequests == 1)
    }

    @Test func unregisterFallsBackToTheRecordedToken() async {
        store.record = PushRegistrationRecord(
            token: "feed",
            environment: .production,
            accountID: sessionA.accountID,
            sessionFingerprint: PushNotificationCoordinator.sessionFingerprint("token-a"),
            registeredAt: environment.now
        )
        await registrar.setLiveToken("token-a")
        let coordinator = makeCoordinator()
        await coordinator.unregisterCurrentDevice(sessionToken: "token-a", timeout: .seconds(5))
        #expect(await registrar.unregistered == ["feed"])
    }

    @Test func unregisterWithoutATokenDoesNothing() async {
        let coordinator = makeCoordinator()
        await coordinator.unregisterCurrentDevice(sessionToken: "token-a", timeout: .seconds(5))
        #expect(await registrar.unregistered.isEmpty)
    }

    @Test func unregisterTimeoutAndErrorsAreTolerated() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await coordinator.didReceiveDeviceToken("abcd")
        await registrar.setHangsUnregister(true)

        let clock = ContinuousClock()
        let elapsed = await clock.measure {
            await coordinator.unregisterCurrentDevice(sessionToken: "token-a", timeout: .milliseconds(100))
        }
        #expect(elapsed < .seconds(5))
        #expect(await registrar.unregistered.isEmpty)

        await registrar.setHangsUnregister(false)
        await registrar.setFailsRequests(true)
        await coordinator.unregisterCurrentDevice(sessionToken: "token-a", timeout: .seconds(5))
        #expect(await registrar.unregistered.isEmpty)
    }

    @Test func clearLocalStateIsIdempotent() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await coordinator.didReceiveDeviceToken("abcd")
        coordinator.receiveNotificationResponse(
            PushNotificationPayload(
                version: 1,
                type: "reply",
                accountNodeID: sessionA.accountID,
                actorHandle: nil,
                postNodeID: "p"
            )
        )

        await coordinator.clearLocalState()
        await coordinator.clearLocalState()

        #expect(store.record == nil)
        #expect(coordinator.pendingPayload == nil)
        #expect(center.removedDeliveredCount == 2)
        #expect(center.badgeCounts == [0, 0])
    }

    @Test func badgeUpdatesApplyInOrderAndClampNegativeCounts() async {
        let coordinator = makeCoordinator()
        coordinator.updateBadge(5)
        coordinator.updateBadge(-1)
        coordinator.updateBadge(2)
        await coordinator.clearLocalState()
        #expect(center.badgeCounts == [5, 0, 2, 0])
    }

    @Test func userDefaultsRecordStoreRoundTrips() throws {
        let suite = "PushNotificationCoordinatorTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsPushRegistrationRecordStore(defaults: defaults)
        let record = PushRegistrationRecord(
            token: "abcd",
            environment: .sandbox,
            accountID: "QWNjb3VudDph",
            sessionFingerprint: PushNotificationCoordinator.sessionFingerprint("token-a"),
            registeredAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
        #expect(store.load() == nil)
        store.save(record)
        #expect(store.load() == record)
        store.clear()
        #expect(store.load() == nil)
    }
}
