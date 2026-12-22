// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Unions {
  nonisolated static let PublishArticleDraftResult = Union(
    name: "PublishArticleDraftResult",
    possibleTypes: [
      HackersPub.Objects.ActorSuspendedError.self,
      HackersPub.Objects.ArticleDraftConflictError.self,
      HackersPub.Objects.InvalidInputError.self,
      HackersPub.Objects.NotAuthenticatedError.self,
      HackersPub.Objects.OrganizationPermissionError.self,
      HackersPub.Objects.PublishArticleDraftPayload.self
    ]
  )
}