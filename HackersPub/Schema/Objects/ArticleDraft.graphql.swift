// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Objects {
  /// An unpublished article draft. A draft belongs to a workspace account: the owner's personal account, or an organization whose accepted members share it. Visible only to the owner and accepted organization members (not even moderators can read them), and promoted to an `Article` via the `publishArticleDraft` mutation.
  nonisolated static let ArticleDraft = ApolloAPI.Object(
    typename: "ArticleDraft",
    implementedInterfaces: [HackersPub.Interfaces.Node.self],
    keyFields: nil
  )
}