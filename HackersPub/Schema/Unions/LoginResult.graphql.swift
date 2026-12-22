// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Unions {
  nonisolated static let LoginResult = Union(
    name: "LoginResult",
    possibleTypes: [
      HackersPub.Objects.AccountNotFoundError.self,
      HackersPub.Objects.EmailLoginUnavailableError.self,
      HackersPub.Objects.LoginChallenge.self,
      HackersPub.Objects.LoginEmailDeliveryFailedError.self,
      HackersPub.Objects.LoginRateLimitedError.self
    ]
  )
}