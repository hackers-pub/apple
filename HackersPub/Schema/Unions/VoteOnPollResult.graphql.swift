// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Unions {
  nonisolated static let VoteOnPollResult = Union(
    name: "VoteOnPollResult",
    possibleTypes: [
      HackersPub.Objects.ActorSuspendedError.self,
      HackersPub.Objects.InvalidInputError.self,
      HackersPub.Objects.NotAuthenticatedError.self,
      HackersPub.Objects.OrganizationPermissionError.self,
      HackersPub.Objects.VoteOnPollPayload.self
    ]
  )
}