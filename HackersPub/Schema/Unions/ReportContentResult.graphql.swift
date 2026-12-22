// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Unions {
  nonisolated static let ReportContentResult = Union(
    name: "ReportContentResult",
    possibleTypes: [
      HackersPub.Objects.DuplicateReportError.self,
      HackersPub.Objects.Flag.self,
      HackersPub.Objects.InvalidInputError.self,
      HackersPub.Objects.NotAuthenticatedError.self
    ]
  )
}