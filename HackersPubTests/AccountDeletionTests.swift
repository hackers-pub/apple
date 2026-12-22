import Foundation
@testable import HackersPub
import Testing

/// Runs the whole flow against a scripted server: the real requests, the model and the session.
@MainActor
struct AccountDeletionTests {
    private let deletion = "DeleteAccountMutation"
    private let viewerQuery = "ViewerQuery"

    @MainActor
    private struct Flow {
        let device: AuthTestDevice
        let manager: AuthManager
        let model: AccountDeletionModel

        var isSignedIn: Bool {
            get async {
                let hasCredential = await device.credentials.value(for: "sessionToken") == "alice-token"
                let hasDraft = await device.hasDraft(of: "account-1")
                let isSignedIn = manager.sessionToken == "alice-token"
                #expect(hasCredential == isSignedIn)
                #expect(hasDraft == isSignedIn)
                return isSignedIn
            }
        }
    }

    private func makeFlow(typed username: String = "alice") async -> Flow {
        let device = await AuthTestDevice(token: "alice-token")
        await device.leaveDrafts()
        device.server.reply(to: viewerQuery, AuthTestServer.viewer())
        let manager = device.launch()
        await manager.loadSession()
        let model = AccountDeletionModel(
            account: .alice,
            service: LiveAccountDeletionService(client: manager.client),
            binding: AuthRequestCredentialBinding(sessionToken: "alice-token"),
            onDeleted: { await manager.finishAccountDeletion(sessionToken: "alice-token") },
            onSessionRejected: { await manager.fetchViewer() }
        )
        model.typedUsername = username
        return Flow(device: device, manager: manager, model: model)
    }

    private nonisolated static func answer(_ type: String, _ fields: String) -> AuthTestServer.Reply {
        .json(#"{"data": {"deleteAccount": {"__typename": "\#(type)", \#(fields)}}}"#)
    }

    private nonisolated static let confirmation = answer(
        "DeleteAccountPayload",
        #""deletedAccountId": "account-1", "username": "alice""#
    )

    @Test(arguments: ["", "Alice", "@alice", "alic", "bob"])
    func nothingIsSentWithoutTheExactUsername(typed: String) async {
        let flow = await makeFlow(typed: typed)

        #expect(!flow.model.canDelete)
        await flow.model.delete()

        #expect(flow.device.server.requests(deletion).isEmpty)
        #expect(await flow.isSignedIn)
    }

    @Test func aConfirmedDeletionEndsTheSession() async {
        let flow = await makeFlow(typed: " alice\n")
        flow.device.server.reply(to: deletion, Self.confirmation)

        await flow.model.delete()

        #expect(flow.model.phase == .deleted)
        #expect(await !flow.isSignedIn)
        #expect(flow.device.server.requests(deletion).map(\.authorization) == ["Bearer alice-token"])
        // The session went with the account.
        #expect(flow.device.server.requests("RevokeSessionMutation").isEmpty)
        #expect(!flow.model.canDelete)
    }

    @Test func theSessionStaysUntilTheServerAnswers() async {
        let flow = await makeFlow()
        flow.device.server.reply(to: deletion, .stall)

        let deletionTask = Task { await flow.model.delete() }
        await flow.device.server.waitForRequest(deletion)
        #expect(flow.model.phase == .deleting)
        #expect(await flow.isSignedIn)
        await flow.model.delete()

        flow.device.server.reply(to: viewerQuery, AuthTestServer.viewer())
        flow.device.server.failStalledRequests()
        await deletionTask.value
        #expect(flow.device.server.requests(deletion).count == 1)
    }

    @Test(arguments: [
        (answer("AccountDeletionUnavailableError", #""unavailable": """#), AccountDeletionRefusal.unavailable),
        (answer("LastOrganizationAdminError", #""message": "Raw server text""#), .lastOrganizationAdmin),
        (answer("LastOrganizationMemberError", #""message": "Raw server text""#), .lastOrganizationMember)
    ])
    func aRefusalKeepsTheSession(reply: AuthTestServer.Reply, refusal: AccountDeletionRefusal) async {
        let flow = await makeFlow()
        flow.device.server.reply(to: deletion, reply)

        await flow.model.delete()

        #expect(flow.model.phase == .refused(refusal))
        #expect(await flow.isSignedIn)
        #expect(flow.device.server.requests(viewerQuery).count == 1)
        #expect(flow.model.canDelete)
    }

    @Test(arguments: [
        (AuthTestServer.Reply.failure(.notConnectedToInternet), UserFacingError.Category.offline),
        (.json("Blocked", status: 403), .notAllowed),
        (answer("NotAuthorizedError", #""notAuthorized": """#), .notAllowed),
        (answer("InvalidInputError", #""inputPath": "id""#), .invalidInput(field: "id"))
    ])
    func aRequestThatDidNothingKeepsTheSession(
        reply: AuthTestServer.Reply,
        category: UserFacingError.Category
    ) async {
        let flow = await makeFlow()
        flow.device.server.reply(to: deletion, reply)

        await flow.model.delete()

        #expect(flow.model.phase == .failed(UserFacingError(category: category, context: .accountDeletion)))
        #expect(await flow.isSignedIn)
        #expect(flow.device.server.requests(viewerQuery).count == 1)
        #expect(flow.device.server.requests(deletion).count == 1)
    }

    private nonisolated static let lostAnswers: [AuthTestServer.Reply] = [
        .failure(.timedOut),
        .failure(.networkConnectionLost),
        .json("Bad gateway", status: 502),
        .json(#"{"data": null, "errors": [{"message": "Internal error"}]}"#),
        .json("not JSON")
    ]

    @Test(arguments: lostAnswers)
    func aLostAnswerEndsTheSessionOnceTheAccountIsGone(reply: AuthTestServer.Reply) async {
        let flow = await makeFlow()
        flow.device.server.reply(to: deletion, reply)
        flow.device.server.reply(to: viewerQuery, .json(#"{"data": {"viewer": null}}"#))

        await flow.model.delete()

        #expect(flow.model.phase == .deleted)
        #expect(await !flow.isSignedIn)
        #expect(flow.device.server.requests(deletion).count == 1)
    }

    @Test(arguments: lostAnswers)
    func aLostAnswerKeepsTheSessionWhileTheAccountExists(reply: AuthTestServer.Reply) async {
        let flow = await makeFlow()
        flow.device.server.reply(to: deletion, reply)
        flow.device.server.reply(to: viewerQuery, AuthTestServer.viewer())

        await flow.model.delete()

        #expect(flow.model.phase == .stillExists)
        #expect(await flow.isSignedIn)
        #expect(flow.device.server.requests(deletion).count == 1)

        // The first request may finish late.
        flow.device.server.reply(to: viewerQuery, .json(#"{"data": {"viewer": null}}"#))
        await flow.model.checkAgain()
        #expect(flow.model.phase == .deleted)
        #expect(await !flow.isSignedIn)
        #expect(flow.device.server.requests(deletion).count == 1)
    }

    @Test(arguments: [
        AuthTestServer.Reply.failure(.timedOut),
        .json("Unauthorized", status: 401),
        .json(#"{"data": {"viewer": null}, "errors": [{"message": "Internal error"}]}"#),
        AuthTestServer.viewer(id: "account-2", username: "bob")
    ])
    func withoutProofTheOutcomeStaysOpen(check: AuthTestServer.Reply) async {
        let flow = await makeFlow()
        flow.device.server.reply(to: deletion, .failure(.timedOut))
        flow.device.server.reply(to: viewerQuery, check)

        await flow.model.delete()

        #expect(flow.model.phase == .uncertain)
        #expect(await flow.isSignedIn)
        // A second deletion has to wait until the first one is settled.
        #expect(!flow.model.canDelete)
        await flow.model.delete()
        #expect(flow.device.server.requests(deletion).count == 1)
    }

    @Test func aRejectedSessionSignsOutWithoutCountingAsDeletion() async {
        let flow = await makeFlow()
        flow.device.server.reply(to: deletion, Self.answer("NotAuthenticatedError", #""notAuthenticated": """#))
        flow.device.server.reply(to: viewerQuery, .json(#"{"data": {"viewer": null}}"#))

        await flow.model.delete()

        #expect(flow.model.phase == .failed(UserFacingError(category: .signedOut, context: .accountDeletion)))
        #expect(flow.manager.sessionToken == nil)
        #expect(await flow.device.hasDraft(of: "account-1"))
    }

    @Test func aRejectionAfterALostAnswerMeansTheAccountMayBeGone() async {
        let flow = await makeFlow()
        flow.device.server.reply(
            to: deletion,
            .failure(.timedOut),
            Self.answer("NotAuthenticatedError", #""notAuthenticated": """#)
        )
        flow.device.server.reply(
            to: viewerQuery,
            AuthTestServer.viewer(),
            .json(#"{"data": {"viewer": null}}"#)
        )

        await flow.model.delete()
        #expect(flow.model.phase == .stillExists)
        await flow.model.delete()

        #expect(flow.model.phase == .deleted)
        #expect(await !flow.isSignedIn)
        // Launch and the two checks. Another question could end the session as merely expired first.
        #expect(flow.device.server.requests(viewerQuery).count == 3)
    }

    @Test func anotherAccountsSessionIsNeverUsed() async throws {
        let flow = await makeFlow()
        flow.device.server.reply(to: viewerQuery, AuthTestServer.viewer(id: "account-2", username: "bob"))
        try await flow.manager.persistAndInstallSession("bob-token")

        await flow.model.delete()

        #expect(flow.device.server.requests(deletion).isEmpty)
        #expect(flow.manager.sessionToken == "bob-token")
        #expect(flow.manager.accountIdentity?.username == "bob")
    }
}
