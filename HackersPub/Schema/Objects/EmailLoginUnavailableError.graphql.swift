// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Objects {
  /// Returned by `loginByUsername` when a personal account exists but has no verified email address. Email sign-in is unavailable; an already registered passkey may still authenticate the account. Email-address lookup retains its generic not-found response.
  nonisolated static let EmailLoginUnavailableError = ApolloAPI.Object(
    typename: "EmailLoginUnavailableError",
    implementedInterfaces: [],
    keyFields: nil
  )
}