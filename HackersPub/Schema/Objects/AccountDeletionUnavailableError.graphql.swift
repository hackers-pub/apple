// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Objects {
  /// Returned when the account cannot be deleted because it is linked to moderation audit records that must remain intact. The reason is intentionally generic so clients do not expose moderation internals.
  nonisolated static let AccountDeletionUnavailableError = ApolloAPI.Object(
    typename: "AccountDeletionUnavailableError",
    implementedInterfaces: [],
    keyFields: nil
  )
}