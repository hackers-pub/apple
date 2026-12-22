// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Unions {
  nonisolated static let DeleteAccountResult = Union(
    name: "DeleteAccountResult",
    possibleTypes: [
      HackersPub.Objects.AccountDeletionUnavailableError.self,
      HackersPub.Objects.DeleteAccountPayload.self,
      HackersPub.Objects.InvalidInputError.self,
      HackersPub.Objects.LastOrganizationAdminError.self,
      HackersPub.Objects.LastOrganizationMemberError.self,
      HackersPub.Objects.NotAuthenticatedError.self,
      HackersPub.Objects.NotAuthorizedError.self
    ]
  )
}