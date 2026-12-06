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

        coordinator.clearDeliveredNotifications()

        #expect(center.removedDeliveredCount == 1)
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

    @Test func unregisterBeforeSignOutUsesTheEndingSessionCredential() async {
        let coordinator = await registeredCoordinator()

        await coordinator.unregisterBeforeSignOut(sessionToken: "token-a", timeout: .seconds(1))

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
        readState.onMarkedRead = { counts.append($0) }

        let outcome = await readState.markDisplayedNotificationsAsRead(upTo: "uuid-1", for: session)

        #expect(outcome == .marked)
        #expect(counts == [0])
    }

    @Test func aFailedMarkDoesNotReportReadState() async {
        var counts: [Int] = []
        let readState = NotificationReadState(
            mark: { _ in throw URLError(.notConnectedToInternet) },
            fetchUnreadCount: { _ in 0 }
        )
        readState.onMarkedRead = { counts.append($0) }

        _ = await readState.markDisplayedNotificationsAsRead(upTo: "uuid-1", for: session)

        #expect(counts.isEmpty)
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

@MainActor
struct PushPreviewPolicySettingsModelTests {
    @Test func loadsThenSavesTheConfirmedPolicy() async {
        var saved: [(String, HackersPub.PushNotificationPreviewPolicy)] = []
        let model = PushPreviewPolicySettingsModel(
            load: { PushPreviewPolicySnapshot(accountID: "acct", policy: .publicOnly) },
            save: { id, policy in
                saved.append((id, policy))
                return policy
            }
        )

        await model.reload()
        #expect(model.policy == .publicOnly)

        await model.select(.all)

        #expect(model.policy == .all)
        #expect(saved.count == 1)
        #expect(saved.first?.0 == "acct")
        #expect(saved.first?.1 == .all)
        #expect(model.errorMessage == nil)
        #expect(!model.isSaving)
    }

    @Test func aFailedSaveRevertsAndReportsAnError() async {
        let model = PushPreviewPolicySettingsModel(
            load: { PushPreviewPolicySnapshot(accountID: "acct", policy: .none) },
            save: { _, _ in throw URLError(.timedOut) }
        )
        await model.reload()

        await model.select(.all)

        #expect(model.policy == HackersPub.PushNotificationPreviewPolicy.none)
        #expect(model.errorMessage != nil)
        #expect(!model.isSaving)
    }

    @Test func aFailedLoadDisablesSelection() async {
        var saveCount = 0
        let model = PushPreviewPolicySettingsModel(
            load: { throw URLError(.notConnectedToInternet) },
            save: { _, policy in
                saveCount += 1
                return policy
            }
        )
        await model.reload()

        await model.select(.all)

        #expect(model.policy == nil)
        #expect(model.errorMessage != nil)
        #expect(saveCount == 0)
    }
}
