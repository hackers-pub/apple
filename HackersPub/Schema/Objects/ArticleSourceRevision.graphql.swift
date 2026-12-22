// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Objects {
  /// An immutable snapshot of an article original's title and Markdown body, used as the baseline a translation was reviewed against and as the left-hand side of the source comparison shown to translators. Snapshots hold unpublished draft text before publication, so they are readable only by accounts authorized to edit the owning draft or article, and never through a public article endpoint.
  nonisolated static let ArticleSourceRevision = ApolloAPI.Object(
    typename: "ArticleSourceRevision",
    implementedInterfaces: [HackersPub.Interfaces.Node.self],
    keyFields: nil
  )
}