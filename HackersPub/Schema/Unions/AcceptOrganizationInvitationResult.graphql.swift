// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Unions {
  nonisolated static let AcceptOrganizationInvitationResult = Union(
    name: "AcceptOrganizationInvitationResult",
    possibleTypes: [
      HackersPub.Objects.AcceptOrganizationInvitationPayload.self,
      HackersPub.Objects.NotAuthenticatedError.self,
      HackersPub.Objects.NotAuthorizedError.self,
      HackersPub.Objects.OrganizationMembershipError.self
    ]
  )
}