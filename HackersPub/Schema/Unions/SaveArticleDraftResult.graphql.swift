// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Unions {
  nonisolated static let SaveArticleDraftResult = Union(
    name: "SaveArticleDraftResult",
    possibleTypes: [
      HackersPub.Objects.ArticleDraftConflictError.self,
      HackersPub.Objects.InvalidInputError.self,
      HackersPub.Objects.NotAuthenticatedError.self,
      HackersPub.Objects.OrganizationPermissionError.self,
      HackersPub.Objects.SaveArticleDraftPayload.self
    ]
  )
}