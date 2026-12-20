import Foundation
@testable import HackersPub
import Testing

@MainActor
struct PushNotificationUnregisterOrderingTests {
    private let registrar = FakePushRegistrar()
    private let center = FakePushNotificationCenter()
    private let remote = FakePushRemoteRegistration()
    private let store = InMemoryPushRecordStore()
    private let environment = PushTestEnvironment()
    private let sessionA = NotificationReadSession(accountID: "QWNjb3VudDph", sessionToken: "token-a")
    private let sessionB = NotificationReadSession(accountID: "QWNjb3VudDpi", sessionToken: "token-b")

    private func makeCoordinator() -> PushNotificationCoordinator {
        let environment = environment
        return PushNotificationCoordinator(
            registrar: registrar,
            center: center,
            remoteRegistration: remote,
            recordStore: store,
            environment: { environment.apnsEnvironment },
            now: { environment.now }
        )
    }

    private func signIn(_ coordinator: PushNotificationCoordinator, _ session: NotificationReadSession) async {
        await registrar.setLiveToken(session.sessionToken)
        await coordinator.sessionDidChange(session)
    }

    @Test func unregisterOrdersInFlightRegistrationBeforeUnregisterAndBlocksNewOnes() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await registrar.setHoldsRequests(true)

        let registration = Task { @MainActor in await coordinator.didReceiveDeviceToken("abcd") }
        await registrar.waitForHeldRequests(1)

        let unregister = Task { @MainActor in
            await coordinator.unregisterCurrentDevice(sessionToken: "token-a", timeout: .seconds(5))
        }
        for _ in 0 ..< 20 { await Task.yield() }
        #expect(await registrar.unregistered.isEmpty)

        await registrar.releaseHeldRequests()
        await registration.value
        await unregister.value

        #expect(await registrar.events == ["register:abcd", "unregister:abcd"])
        #expect(store.record == nil)

        // New triggers while the ending session is still installed must not re-register it.
        await registrar.setHoldsRequests(false)
        await coordinator.didReceiveDeviceToken("ef01")
        await coordinator.appDidBecomeActive()
        #expect(await registrar.sent.count == 1)
    }

    @Test func endingOneSessionDoesNotBlockReplacementSessionRegistration() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await registrar.setHoldsRequests(true)

        let registrationA = Task { @MainActor in await coordinator.didReceiveDeviceToken("abcd") }
        await registrar.waitForHeldRequests(1)

        let unregisterA = Task { @MainActor in
            await coordinator.unregisterCurrentDevice(sessionToken: "token-a", timeout: .seconds(5))
        }
        for _ in 0 ..< 10 { await Task.yield() }

        // A replacement session takes over while session A's unregister is still waiting.
        await registrar.setHoldsRequests(false)
        await registrar.setLiveToken(sessionB.sessionToken)
        await coordinator.sessionDidChange(sessionB)

        #expect(await registrar.sent.count == 1)
        #expect(store.record?.accountID == sessionB.accountID)

        await registrar.releaseHeldRequests()
        await registrationA.value
        await unregisterA.value
        #expect(store.record?.accountID == sessionB.accountID)
    }

    @Test func unregisterTimeoutBoundsStuckInFlightRegistration() async {
        let coordinator = makeCoordinator()
        await signIn(coordinator, sessionA)
        await registrar.setHoldsRequests(true)

        let registration = Task { @MainActor in await coordinator.didReceiveDeviceToken("abcd") }
        await registrar.waitForHeldRequests(1)

        let clock = ContinuousClock()
        let elapsed = await clock.measure {
            await coordinator.unregisterCurrentDevice(sessionToken: "token-a", timeout: .milliseconds(100))
        }
        #expect(elapsed < .seconds(5))
        #expect(await registrar.unregistered.isEmpty)

        await registrar.releaseHeldRequests()
        await registration.value
        for _ in 0 ..< 10 { await Task.yield() }
        #expect(await registrar.unregistered.isEmpty)
        #expect(store.record == nil)
    }
}
