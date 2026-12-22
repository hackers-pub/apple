import Apollo
import Foundation
import Observation

/// Accepts organization invitations from the notification list of one session.
@MainActor
@Observable
final class NotificationInvitations {
    enum Status: Equatable {
        case accepting
        case accepted
        case failed(UserFacingError)
    }

    /// Kept until the list belongs to another account, because a loaded
    /// notification goes on saying that the invitation is open.
    private var statuses: [String: Status] = [:]
    @ObservationIgnored private let session: NotificationReadSession
    @ObservationIgnored private let client: ApolloClient

    init(session: NotificationReadSession, client: ApolloClient = apolloClient) {
        self.session = session
        self.client = client
    }

    func status(ofNotification id: String) -> Status? {
        statuses[id]
    }

    func accept(organizationID: String, notificationID: String) async {
        guard statuses[notificationID] != .accepting, statuses[notificationID] != .accepted else { return }
        statuses[notificationID] = .accepting
        do {
            // Never joins with another account after a switch.
            let binding = AuthRequestCredentialBinding(sessionToken: session.sessionToken)
            try await AuthRequestCredentialBinding.$current.withValue(binding) {
                try await send(organizationID: organizationID)
            }
            statuses[notificationID] = .accepted
        } catch where UserFacingErrorMapper.isCancellation(error) {
            statuses[notificationID] = nil
        } catch {
            statuses[notificationID] = .failed(UserFacingErrorMapper.map(error, context: .notifications))
        }
    }

    private func send(organizationID: String) async throws {
        let mutation = HackersPub.AcceptOrganizationInvitationMutation(organizationId: organizationID)
        let result = try await client.payload(of: mutation).acceptOrganizationInvitation
        guard result.asAcceptOrganizationInvitationPayload == nil else { return }
        if result.asOrganizationMembershipError != nil {
            // The invitation was withdrawn.
            throw ServiceResponseError.notFound
        }
        throw ServiceResponseError(
            invalidInputPath: nil,
            isNotAuthenticated: result.asNotAuthenticatedError != nil,
            isNotAllowed: result.asNotAuthorizedError != nil
        )
    }
}
