// @generated
// This file was automatically generated and should not be edited.

@_spi(Internal) import ApolloAPI

public extension HackersPub {
  /// Role held by a personal account inside an organization account.
  nonisolated enum OrganizationMemberRole: String, EnumType {
    /// Can update organization settings and manage organization members.
    case admin = "ADMIN"
    /// Can act as the organization for posting and social actions, but cannot manage settings or membership.
    case member = "MEMBER"
  }

}