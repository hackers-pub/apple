import Apollo
import Foundation
@testable import HackersPub
import Testing

@MainActor
@Suite("Organization invitations in notifications")
struct NotificationInvitationsTests {
    private static let accept = HackersPub.AcceptOrganizationInvitationMutation.operationName

    private func makeInvitations(_ answers: [StubNetworkTransport.Answer]) -> (NotificationInvitations, StubNetworkTransport) {
        let transport = StubNetworkTransport([Self.accept: answers])
        let session = NotificationReadSession(accountID: "alice", sessionToken: "token")
        return (NotificationInvitations(session: session, client: transport.makeClient()), transport)
    }

    private func answer(_ typename: String, _ fields: String) -> StubNetworkTransport.Answer {
        .data(#"{"acceptOrganizationInvitation": {"__typename": "\#(typename)", \#(fields)}}"#)
    }

    private var membership: StubNetworkTransport.Answer {
        answer("AcceptOrganizationInvitationPayload", """
        "membership": {"__typename": "OrganizationMembership", "role": "MEMBER", "accepted": "2026-01-01T00:00:00Z",
          "organization": {"__typename": "Account", "id": "team", "name": "Team", "handle": "@team@example.com"}}
        """)
    }

    @Test("UX-5p: a failed request can be repeated, and an accepted invitation is not sent again")
    func acceptance() async {
        let (invitations, transport) = makeInvitations([.failure(URLError(.timedOut)), membership])
        #expect(invitations.status(ofNotification: "n") == nil)
        await invitations.accept(organizationID: "team", notificationID: "n")
        #expect(invitations.status(ofNotification: "n")
            == .failed(UserFacingError(category: .timedOut, context: .notifications)))

        await invitations.accept(organizationID: "team", notificationID: "n")
        #expect(invitations.status(ofNotification: "n") == .accepted)
        await invitations.accept(organizationID: "team", notificationID: "n")
        #expect(transport.requests.count == 2)
        #expect(invitations.status(ofNotification: "other") == nil)
    }

    @Test("Refusals are told apart", arguments: [
        ("OrganizationMembershipError", #""message": "The invitation does not exist.""#, UserFacingError.Category.notFound),
        ("NotAuthenticatedError", #""notAuthenticated": """#, .signedOut),
        ("NotAuthorizedError", #""notAuthorized": """#, .notAllowed)
    ])
    func refusals(typename: String, fields: String, category: UserFacingError.Category) async {
        let (invitations, _) = makeInvitations([answer(typename, fields)])
        await invitations.accept(organizationID: "team", notificationID: "n")
        #expect(invitations.status(ofNotification: "n")
            == .failed(UserFacingError(category: category, context: .notifications)))
    }
}
