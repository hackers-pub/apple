import Foundation
@testable import HackersPub
import Testing
import UserNotifications

@MainActor
struct PushNotificationIntegrationTests {
    private let center = FakePushNotificationCenter()
    private let store = InMemoryPushRecordStore()
    private let registrar = FakePushRegistrar()
    private let session = NotificationReadSession(accountID: "QWNjb3VudDph", sessionToken: "token-a")

    private func makeCoordinator() -> PushNotificationCoordinator {
        PushNotificationCoordinator(
            registrar: registrar,
            center: center,
            remoteRegistration: FakePushRemoteRegistration(),
            recordStore: store,
            environment: { .sandbox },
            now: { Date(timeIntervalSince1970: 1_800_000_000) }
        )
    }

    private func registeredCoordinator() async -> PushNotificationCoordinator {
        let coordinator = makeCoordinator()
        await registrar.setLiveToken(session.sessionToken)
        await coordinator.sessionDidChange(session)
        await coordinator.didReceiveDeviceToken("ABCDEF")
        return coordinator
    }

    @Test func clearingDeliveredNotificationsKeepsTheRegistrationRecord() async {
        let coordinator = await registeredCoordinator()
        #expect(store.record != nil)
        center.deliveredIdentifiers = ["n1", "n2"]

        let snapshot = await coordinator.snapshotDeliveredNotificationIdentifiers()
        coordinator.clearDeliveredNotifications(identifiers: snapshot)

        #expect(center.removedDeliveredCount == 0)
        #expect(center.removedDeliveredIdentifierBatches == [["n1", "n2"]])
        #expect(center.deliveredIdentifiers.isEmpty)
        #expect(store.record?.token == "abcdef")
        #expect(center.badgeCounts.isEmpty)
    }

    @Test func sessionEndedForgetsTheSessionAndClearsLocalStateIdempotently() async {
        let coordinator = await registeredCoordinator()

        await coordinator.sessionEnded()
        await coordinator.sessionEnded()

        #expect(store.record == nil)
        #expect(center.removedDeliveredCount == 2)
        #expect(center.badgeCounts == [0, 0])
        // A new token after sign-out must not register for the ended session.
        await coordinator.didReceiveDeviceToken("123456")
        #expect(await registrar.sent.count == 1)
    }

    @Test func unregisteringUsesTheEndingSessionCredential() async {
        let coordinator = await registeredCoordinator()

        await coordinator.unregisterCurrentDevice(sessionToken: "token-a", timeout: .seconds(1))

        #expect(await registrar.unregistered == ["abcdef"])
        #expect(await registrar.refusedRequests == 0)
    }

    @Test func authorizationStatusIsMarkedLoadedOnlyAfterTheFirstRead() async {
        center.status = .notDetermined
        let coordinator = makeCoordinator()
        #expect(!coordinator.hasLoadedAuthorizationStatus)

        await coordinator.refreshAuthorization()

        #expect(coordinator.hasLoadedAuthorizationStatus)
        #expect(coordinator.authorizationStatus == .notDetermined)
        #expect(center.authorizationRequests == 0)
    }

    struct VisibilityCase: Sendable, CustomTestStringConvertible {
        let loaded: Bool
        let status: UNAuthorizationStatus
        let signedIn: Bool
        let dismissed: Bool
        let expected: Bool

        var testDescription: String {
            "loaded=\(loaded) status=\(status.rawValue) signedIn=\(signedIn) dismissed=\(dismissed)"
        }
    }

    @Test(arguments: [
        VisibilityCase(loaded: true, status: .notDetermined, signedIn: true, dismissed: false, expected: true),
        VisibilityCase(loaded: false, status: .notDetermined, signedIn: true, dismissed: false, expected: false),
        VisibilityCase(loaded: true, status: .authorized, signedIn: true, dismissed: false, expected: false),
        VisibilityCase(loaded: true, status: .denied, signedIn: true, dismissed: false, expected: false),
        VisibilityCase(loaded: true, status: .notDetermined, signedIn: false, dismissed: false, expected: false),
        VisibilityCase(loaded: true, status: .notDetermined, signedIn: true, dismissed: true, expected: false)
    ])
    func explanationCardVisibility(_ testCase: VisibilityCase) {
        #expect(PushNotificationExplanationPolicy.shouldShow(
            hasLoadedStatus: testCase.loaded,
            status: testCase.status,
            isSignedIn: testCase.signedIn,
            isDismissed: testCase.dismissed
        ) == testCase.expected)
    }

    @Test func markingNotificationsReadReportsTheConfirmedUnreadCount() async {
        var counts: [Int] = []
        let readState = NotificationReadState(
            mark: { _ in },
            fetchUnreadCount: { _ in 0 }
        )
        readState.beginMarkedRead = { { counts.append($0) } }

        let outcome = await readState.markDisplayedNotificationsAsRead(upTo: "uuid-1", created: "2026-01-01T00:00:00Z", for: session)

        #expect(outcome == .marked)
        #expect(counts == [0])
    }

    @Test func aFailedMarkDoesNotReportReadState() async {
        var counts: [Int] = []
        let readState = NotificationReadState(
            mark: { _ in throw URLError(.notConnectedToInternet) },
            fetchUnreadCount: { _ in 0 }
        )
        readState.beginMarkedRead = { { counts.append($0) } }

        _ = await readState.markDisplayedNotificationsAsRead(upTo: "uuid-1", created: "2026-01-01T00:00:00Z", for: session)

        #expect(counts.isEmpty)
    }

    @Test func markingNotificationsReadPreservesNotificationsDeliveredAfterSnapshot() async {
        let coordinator = await registeredCoordinator()
        center.deliveredIdentifiers = ["old-1", "old-2"]

        let readState = NotificationReadState(
            mark: { _ in },
            fetchUnreadCount: { _ in
                // A new push arrives while the unread-count response is in flight.
                self.center.deliveredIdentifiers.append("new-3")
                return 0
            }
        )
        readState.beginMarkedRead = {
            let snapshot = await coordinator.snapshotDeliveredNotificationIdentifiers()
            return { unreadCount in
                guard unreadCount == 0 else { return }
                coordinator.clearDeliveredNotifications(identifiers: snapshot)
            }
        }

        let outcome = await readState.markDisplayedNotificationsAsRead(upTo: "uuid-1", created: "2026-01-01T00:00:00Z", for: session)

        #expect(outcome == .marked)
        #expect(center.removedDeliveredCount == 0)
        #expect(center.deliveredIdentifiers == ["new-3"])
    }

    @Test func markingNotificationsReadWithRemainingUnreadPreservesDeliveredNotifications() async {
        let coordinator = await registeredCoordinator()
        center.deliveredIdentifiers = ["old-1", "old-2"]

        let readState = NotificationReadState(
            mark: { _ in },
            fetchUnreadCount: { _ in 1 }
        )
        readState.beginMarkedRead = {
            let snapshot = await coordinator.snapshotDeliveredNotificationIdentifiers()
            return { unreadCount in
                guard unreadCount == 0 else { return }
                coordinator.clearDeliveredNotifications(identifiers: snapshot)
            }
        }

        let outcome = await readState.markDisplayedNotificationsAsRead(upTo: "uuid-1", created: "2026-01-01T00:00:00Z", for: session)

        #expect(outcome == .marked)
        #expect(center.deliveredIdentifiers == ["old-1", "old-2"])
        #expect(center.removedDeliveredIdentifierBatches.isEmpty)
    }

    struct ListVisibilityCase: Sendable, CustomTestStringConvertible {
        let isAuthenticated: Bool
        let selectedTab: AppTab
        let hasNotificationsPath: Bool
        let isCompanionPresented: Bool
        let expected: Bool

        var testDescription: String {
            "auth=\(isAuthenticated) tab=\(selectedTab.rawValue) "
                + "path=\(hasNotificationsPath) companion=\(isCompanionPresented)"
        }
    }

    @Test(arguments: [
        ListVisibilityCase(
            isAuthenticated: true, selectedTab: .notifications,
            hasNotificationsPath: false, isCompanionPresented: false, expected: true
        ),
        ListVisibilityCase(
            isAuthenticated: true, selectedTab: .notifications,
            hasNotificationsPath: true, isCompanionPresented: false, expected: false
        ),
        ListVisibilityCase(
            isAuthenticated: true, selectedTab: .notifications,
            hasNotificationsPath: true, isCompanionPresented: true, expected: false
        ),
        ListVisibilityCase(
            isAuthenticated: true, selectedTab: .timeline,
            hasNotificationsPath: false, isCompanionPresented: true, expected: true
        ),
        ListVisibilityCase(
            isAuthenticated: true, selectedTab: .timeline,
            hasNotificationsPath: true, isCompanionPresented: true, expected: true
        ),
        ListVisibilityCase(
            isAuthenticated: true, selectedTab: .timeline,
            hasNotificationsPath: false, isCompanionPresented: false, expected: false
        ),
        ListVisibilityCase(
            isAuthenticated: false, selectedTab: .notifications,
            hasNotificationsPath: false, isCompanionPresented: true, expected: false
        )
    ])
    func notificationsListVisibilityAccountsForPushedDestinationsAndCompanion(_ testCase: ListVisibilityCase) {
        #expect(NotificationsListVisibilityPolicy.isListVisible(
            isAuthenticated: testCase.isAuthenticated,
            selectedTab: testCase.selectedTab,
            hasNotificationsPath: testCase.hasNotificationsPath,
            isCompanionPresented: testCase.isCompanionPresented
        ) == testCase.expected)
    }
}

struct GraphQLPushTargetRegistrarTests {
    @Test func mapsTheBuildEnvironmentToTheSchemaEnum() {
        #expect(GraphQLPushTargetRegistrar.graphQLEnvironment(.production) == .production)
        #expect(GraphQLPushTargetRegistrar.graphQLEnvironment(.sandbox) == .sandbox)
    }

    @Test func successfulPayloadPasses() throws {
        try GraphQLPushTargetRegistrar.validate(
            typename: "RegisterPushNotificationTargetPayload",
            succeeded: true,
            invalidInputPath: nil,
            graphQLErrorMessage: nil
        )
    }

    struct FailureCase: Sendable {
        let typename: String?
        let inputPath: String?
        let message: String?
        let expected: PushTargetRegistrationError
    }

    @Test(arguments: [
        FailureCase(
            typename: "InvalidInputError",
            inputPath: "apnsEnvironment",
            message: nil,
            expected: .invalidInput(inputPath: "apnsEnvironment")
        ),
        FailureCase(typename: "NotAuthenticatedError", inputPath: nil, message: nil, expected: .notAuthenticated),
        FailureCase(
            typename: "SomethingNew",
            inputPath: nil,
            message: nil,
            expected: .unexpectedResult(typename: "SomethingNew")
        ),
        FailureCase(typename: nil, inputPath: nil, message: nil, expected: .missingData),
        FailureCase(typename: nil, inputPath: nil, message: "boom", expected: .graphQLError("boom"))
    ])
    func failuresAreTyped(_ testCase: FailureCase) {
        #expect(throws: testCase.expected) {
            try GraphQLPushTargetRegistrar.validate(
                typename: testCase.typename,
                succeeded: false,
                invalidInputPath: testCase.inputPath,
                graphQLErrorMessage: testCase.message
            )
        }
    }
}
