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

    @Test func foregroundPresentationDependsOnNotificationsVisibility() {
        let coordinator = makeCoordinator()
        var foregroundCount = 0
        var visible = false
        coordinator.onForegroundNotification = { foregroundCount += 1 }
        coordinator.isNotificationsVisible = { visible }

        #expect(coordinator.foregroundPresentationOptions() == [.banner, .list, .sound])
        visible = true
        #expect(coordinator.foregroundPresentationOptions() == [.list])
        #expect(foregroundCount == 2)
    }
}
