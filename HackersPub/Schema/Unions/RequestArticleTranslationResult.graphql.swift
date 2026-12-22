// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Unions {
  nonisolated static let RequestArticleTranslationResult = Union(
    name: "RequestArticleTranslationResult",
    possibleTypes: [
      HackersPub.Objects.InvalidInputError.self,
      HackersPub.Objects.LlmTranslationNotAllowedError.self,
      HackersPub.Objects.NotAuthenticatedError.self,
      HackersPub.Objects.RequestArticleTranslationPayload.self
    ]
  )
}