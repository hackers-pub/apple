import Foundation
@testable import HackersPub
import Testing
import UserNotifications

@MainActor
struct PushNotificationTapRoutingTests {
    private let sessionA = NotificationReadSession(accountID: "QWNjb3VudDph", sessionToken: "token-a")
    private let sessionB = NotificationReadSession(accountID: "QWNjb3VudDpi", sessionToken: "token-b")

    private func makeCoordinator() -> PushNotificationCoordinator {
        PushNotificationCoordinator(
            registrar: FakePushRegistrar(),
            center: FakePushNotificationCenter(),
            remoteRegistration: FakePushRemoteRegistration(),
            recordStore: InMemoryPushRecordStore(),
            environment: { .sandbox },
            now: { Date(timeIntervalSince1970: 1_800_000_000) }
        )
    }

    private func replyPayload(account: String) -> PushNotificationPayload {
        PushNotificationPayload(
            version: 1,
            type: "reply",
            accountNodeID: account,
            actorHandle: nil,
            postNodeID: "Tm90ZTp4"
        )
    }

    @Test func aColdStartTapWaitsForAuthenticationAndResolvesAgainstTheLoadedAccount() {
        let coordinator = makeCoordinator()
        let navigation = NavigationCoordinator()
        coordinator.receiveNotificationResponse(replyPayload(account: sessionA.accountID))

        #expect(!coordinator.dispatchPendingRoute(
            authLoaded: false, signedIn: false, currentAccountNodeID: nil, navigationCoordinator: navigation
        ))
        #expect(coordinator.pendingPayload != nil)

        #expect(coordinator.dispatchPendingRoute(
            authLoaded: true,
            signedIn: true,
            currentAccountNodeID: sessionA.accountID,
            navigationCoordinator: navigation
        ))
        #expect(coordinator.pendingPayload == nil)
        #expect(navigation.currentTab == .notifications)
        #expect(navigation.paths[.notifications] == [.post(id: "Tm90ZTp4")])
        #expect(navigation.hasRequestedTab)
    }

    @Test func aTapForAnotherAccountOnlyOpensTheNotificationsTab() {
        let coordinator = makeCoordinator()
        let navigation = NavigationCoordinator()
        coordinator.receiveNotificationResponse(replyPayload(account: sessionB.accountID))

        coordinator.dispatchPendingRoute(
            authLoaded: true,
            signedIn: true,
            currentAccountNodeID: sessionA.accountID,
            navigationCoordinator: navigation
        )
        #expect(navigation.currentTab == .notifications)
        #expect(navigation.paths[.notifications, default: []].isEmpty)
    }

    @Test func aSignedOutTapIsConsumedWithoutNavigating() {
        let coordinator = makeCoordinator()
        let navigation = NavigationCoordinator()
        let initialTab = navigation.currentTab
        coordinator.receiveNotificationResponse(replyPayload(account: sessionA.accountID))

        #expect(coordinator.dispatchPendingRoute(
            authLoaded: true, signedIn: false, currentAccountNodeID: nil, navigationCoordinator: navigation
        ))
        #expect(coordinator.pendingPayload == nil)
        #expect(navigation.currentTab == initialTab)
        #expect(navigation.paths.values.allSatisfy { $0.isEmpty })
    }

    @Test func aTapOpensOnlyInTheWindowItBelongsTo() {
        let coordinator = makeCoordinator()
        let (first, second) = (NavigationCoordinator(), NavigationCoordinator())
        coordinator.receiveNotificationResponse(replyPayload(account: sessionA.accountID), targetSceneID: "second")

        #expect(!dispatch(coordinator, in: "first", to: first))
        #expect(coordinator.pendingPayload != nil)
        #expect(first.paths.isEmpty)

        #expect(dispatch(coordinator, in: "second", to: second))
        #expect(coordinator.pendingPayload == nil)
        #expect(second.paths[.notifications] == [.post(id: "Tm90ZTp4")])
        #expect(first.currentTab == .timeline)
    }

    @Test func aTapWithoutAWindowGoesToTheFirstOneThatIsReady() {
        let coordinator = makeCoordinator()
        // An earlier tap for a window that is gone must not hold back the next one.
        coordinator.receiveNotificationResponse(replyPayload(account: sessionA.accountID), targetSceneID: "gone")
        coordinator.receiveNotificationResponse(replyPayload(account: sessionA.accountID))

        #expect(dispatch(coordinator, in: "first", to: NavigationCoordinator()))
    }

    private func dispatch(
        _ coordinator: PushNotificationCoordinator,
        in sceneID: String,
        to navigation: NavigationCoordinator
    ) -> Bool {
        coordinator.dispatchPendingRoute(
            authLoaded: true,
            signedIn: true,
            currentAccountNodeID: sessionA.accountID,
            sceneID: sceneID,
            navigationCoordinator: navigation
        )
    }

    @Test func dispatchRoutesEachDestination() {
        let navigation = NavigationCoordinator()
        PushNotificationCoordinator.dispatch(.profile(handle: "alice@hackers.pub"), navigationCoordinator: navigation)
        #expect(navigation.currentTab == .notifications)
        #expect(navigation.paths[.notifications] == [.profile(handle: "alice@hackers.pub")])

        let other = NavigationCoordinator()
        PushNotificationCoordinator.dispatch(.notifications, navigationCoordinator: other)
        #expect(other.currentTab == .notifications)
        #expect(other.hasRequestedTab)
        #expect(other.paths[.notifications, default: []].isEmpty)
    }

    @Test func dispatchCancelsAnInFlightPostRoute() {
        let navigation = NavigationCoordinator()
        let generation = navigation.beginPostRoute()
        PushNotificationCoordinator.dispatch(.notifications, navigationCoordinator: navigation)
        #expect(!navigation.ownsPostRoute(generation))
    }

    @Test func matchingForegroundPushUsesNotificationsVisibilityAndRefreshes() {
        let coordinator = makeCoordinator()
        let payload = PushNotificationPayload(userInfo: ["v": 1, "accountNodeId": sessionA.accountID])
        let probe = ForegroundPushProbe()
        coordinator.currentAccountNodeID = { sessionA.accountID }
        coordinator.onForegroundNotification = { probe.foregroundCount += 1 }
        coordinator.isNotificationsVisible = { probe.isNotificationsVisible }

        #expect(coordinator.foregroundPresentationOptions(for: payload) == [.banner, .list, .sound])
        #expect(probe.foregroundCount == 1)
        probe.isNotificationsVisible = true
        #expect(coordinator.foregroundPresentationOptions(for: payload) == [.list])
        #expect(probe.foregroundCount == 2)
    }

    @Test func aPushThatArrivesWhileTheListIsVisibleTellsTheList() {
        let coordinator = makeCoordinator()
        let probe = ForegroundPushProbe()
        coordinator.currentAccountNodeID = { sessionA.accountID }
        coordinator.isNotificationsVisible = { probe.isNotificationsVisible }
        let observer = NotificationCenter.default.addObserver(
            forName: .pushArrivedWhileNotificationsVisible,
            object: coordinator,
            queue: nil
        ) { _ in
            MainActor.assumeIsolated { probe.foregroundCount += 1 }
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        _ = coordinator.foregroundPresentationOptions(for: replyPayload(account: sessionA.accountID))
        #expect(probe.foregroundCount == 0)

        probe.isNotificationsVisible = true
        _ = coordinator.foregroundPresentationOptions(for: replyPayload(account: sessionB.accountID))
        #expect(probe.foregroundCount == 0)
        _ = coordinator.foregroundPresentationOptions(for: replyPayload(account: sessionA.accountID))
        #expect(probe.foregroundCount == 1)
    }

    @Test func aTapWaitsUntilTheAccountIsKnown() {
        let coordinator = makeCoordinator()
        coordinator.receiveNotificationResponse(replyPayload(account: sessionA.accountID))
        let authManager = AuthManager(authenticatedSessionToken: sessionA.sessionToken) { _ in
            throw CancellationError()
        }

        #expect(!coordinator.dispatchPendingRoute(
            authManager: authManager,
            sceneID: "scene",
            navigationCoordinator: NavigationCoordinator()
        ))
        #expect(coordinator.pendingPayload != nil)
    }

    @Test func foregroundPushForThePreviousAccountIsSuppressed() {
        let coordinator = makeCoordinator()
        coordinator.currentAccountNodeID = { sessionB.accountID }
        expectForegroundSuppression(replyPayload(account: sessionA.accountID), by: coordinator)
    }

    @Test func foregroundPushIsSuppressedWhenSignedOut() {
        expectForegroundSuppression(replyPayload(account: sessionA.accountID), by: makeCoordinator())
    }

    @Test func foregroundPushIsSuppressedWhenTheSignedInViewerIsUnknown() {
        let authManager = AuthManager(authenticatedSessionToken: sessionA.sessionToken) { _ in
            throw CancellationError()
        }
        #expect(authManager.isAuthenticated)
        #expect(authManager.currentAccount == nil)

        let coordinator = makeCoordinator()
        coordinator.currentAccountNodeID = { authManager.currentAccount?.id }
        expectForegroundSuppression(replyPayload(account: sessionA.accountID), by: coordinator)
    }

    @Test func foregroundPushWithoutATargetAccountIsSuppressed() {
        let coordinator = makeCoordinator()
        coordinator.currentAccountNodeID = { sessionA.accountID }
        expectForegroundSuppression(PushNotificationPayload(userInfo: ["v": 1]), by: coordinator)
    }

    @Test(arguments: [nil as Int?, 2])
    func matchingForegroundPushWithMissingOrNewerVersionPresentsAndRefreshes(_ version: Int?) {
        let coordinator = makeCoordinator()
        let probe = ForegroundPushProbe()
        coordinator.currentAccountNodeID = { sessionA.accountID }
        coordinator.onForegroundNotification = { probe.foregroundCount += 1 }
        var userInfo: [AnyHashable: Any] = ["accountNodeId": sessionA.accountID]
        userInfo["v"] = version
        let payload = PushNotificationPayload(userInfo: userInfo)
        #expect(coordinator.foregroundPresentationOptions(for: payload) == [.banner, .list, .sound])
        #expect(probe.foregroundCount == 1)
    }

    private func expectForegroundSuppression(
        _ payload: PushNotificationPayload,
        by coordinator: PushNotificationCoordinator,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let probe = ForegroundPushProbe()
        coordinator.onForegroundNotification = { probe.foregroundCount += 1 }
        #expect(coordinator.foregroundPresentationOptions(for: payload).isEmpty, sourceLocation: sourceLocation)
        #expect(probe.foregroundCount == 0, sourceLocation: sourceLocation)
    }

    @Test func notificationResponseCompletionRunsOnMainThreadFromMainAndBackgroundCallers() async {
        let coordinator = makeCoordinator()
        let accountID = sessionA.accountID
        let userInfo: [AnyHashable: Any] = [
            "v": 1,
            "type": "reply",
            "accountNodeId": accountID,
            "postNodeId": "Tm90ZTp4"
        ]

        var completedOnMainFromMain = false
        var payloadWasStoredBeforeCompletion = false
        coordinator.handleNotificationResponse(
            actionIdentifier: UNNotificationDefaultActionIdentifier,
            userInfo: userInfo
        ) {
            completedOnMainFromMain = Thread.isMainThread
            payloadWasStoredBeforeCompletion = MainActor.assumeIsolated {
                coordinator.pendingPayload == replyPayload(account: sessionA.accountID)
            }
        }
        #expect(completedOnMainFromMain)
        #expect(payloadWasStoredBeforeCompletion)

        _ = coordinator.consumePendingRoute(currentAccountNodeID: sessionA.accountID)
        let completedOnMainFromBackground = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let backgroundUserInfo: [AnyHashable: Any] = [
                    "v": 1,
                    "type": "reply",
                    "accountNodeId": accountID,
                    "postNodeId": "Tm90ZTp4"
                ]
                coordinator.handleNotificationResponse(
                    actionIdentifier: UNNotificationDefaultActionIdentifier,
                    userInfo: backgroundUserInfo
                ) {
                    continuation.resume(returning: Thread.isMainThread)
                }
            }
        }
        #expect(completedOnMainFromBackground)
        #expect(coordinator.pendingPayload == replyPayload(account: sessionA.accountID))
    }

    @Test func dismissNotificationActionCompletesOnMainThreadWithoutStoringPayload() async {
        let coordinator = makeCoordinator()
        let accountID = sessionA.accountID
        let dismissCompletedOnMain = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let backgroundUserInfo: [AnyHashable: Any] = [
                    "v": 1,
                    "type": "reply",
                    "accountNodeId": accountID,
                    "postNodeId": "Tm90ZTp4"
                ]
                coordinator.handleNotificationResponse(
                    actionIdentifier: UNNotificationDismissActionIdentifier,
                    userInfo: backgroundUserInfo
                ) {
                    continuation.resume(returning: Thread.isMainThread)
                }
            }
        }
        #expect(dismissCompletedOnMain)
        #expect(coordinator.pendingPayload == nil)
    }

    @Test func foregroundNotificationCompletionRunsOnMainThreadFromBackgroundCaller() async {
        let coordinator = makeCoordinator()
        let probe = ForegroundPushProbe()
        coordinator.currentAccountNodeID = { sessionA.accountID }
        coordinator.onForegroundNotification = { probe.foregroundCount += 1 }
        coordinator.isNotificationsVisible = { false }

        let result = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                coordinator.handleForegroundNotification(
                    userInfo: ["v": 1, "accountNodeId": sessionA.accountID]
                ) { options in
                    continuation.resume(returning: (Thread.isMainThread, options))
                }
            }
        }
        #expect(result.0)
        #expect(result.1 == [.banner, .list, .sound])
        #expect(probe.foregroundCount == 1)
    }
}

@MainActor
private final class ForegroundPushProbe {
    var foregroundCount = 0
    var isNotificationsVisible = false
}
