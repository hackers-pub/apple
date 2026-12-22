@preconcurrency import Apollo
import Foundation

/// Why the server will not delete an account that is otherwise valid.
enum AccountDeletionRefusal: UserFacingErrorConvertible, Equatable {
    /// Moderation records depend on the account. The server gives no details.
    case unavailable
    case lastOrganizationAdmin
    case lastOrganizationMember

    var userFacingCategory: UserFacingError.Category {
        .notAllowed
    }
}

protocol AccountDeletionServicing: Sendable {
    /// Returns only when the server confirmed the deletion. Throws `AccountDeletionRefusal` or
    /// `ServiceResponseError` for an answer, and transport errors unchanged.
    func deleteAccount(id: String) async throws
    /// Whether the session still belongs to the account.
    func accountExists(id: String) async throws -> Bool
}

struct LiveAccountDeletionService: AccountDeletionServicing {
    private let client: ApolloClient

    init(client: ApolloClient = apolloClient) {
        self.client = client
    }

    func deleteAccount(id: String) async throws {
        let result = try await client.payload(of: HackersPub.DeleteAccountMutation(id: id)).deleteAccount
        if let payload = result.asDeleteAccountPayload {
            guard payload.deletedAccountId == id else { throw ServiceResponseError.unexpectedResponse }
            return
        }
        if result.asAccountDeletionUnavailableError != nil {
            throw AccountDeletionRefusal.unavailable
        }
        if result.asLastOrganizationAdminError != nil {
            throw AccountDeletionRefusal.lastOrganizationAdmin
        }
        if result.asLastOrganizationMemberError != nil {
            throw AccountDeletionRefusal.lastOrganizationMember
        }
        throw ServiceResponseError(
            invalidInputPath: result.asInvalidInputError?.inputPath,
            isNotAuthenticated: result.asNotAuthenticatedError != nil,
            isNotAllowed: result.asNotAuthorizedError != nil
        )
    }

    func accountExists(id: String) async throws -> Bool {
        var requestConfiguration = client.defaultRequestConfiguration
        // The account details stay out of the cache on disk.
        requestConfiguration.writeResultsToCache = false
        let response = try await client.fetch(
            query: HackersPub.ViewerQuery(),
            cachePolicy: .networkOnly,
            requestConfiguration: requestConfiguration
        )
        if let errors = response.errors, !errors.isEmpty {
            throw ServiceResponseError.graphQL(errors)
        }
        guard let data = response.data else { throw ServiceResponseError.unexpectedResponse }
        guard let viewer = data.viewer else { return false }
        guard viewer.id == id else { throw ServiceResponseError.unexpectedResponse }
        return true
    }
}
