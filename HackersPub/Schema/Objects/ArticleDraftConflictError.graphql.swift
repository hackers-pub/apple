// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Objects {
  /// Returned when a save, delete, move, or publish targets a draft revision that no longer matches the stored one, e.g. because another member saved first. `currentRevision` is the revision the server currently holds; reload the draft or retry the operation against that revision. The client must not discard its local text automatically.
  nonisolated static let ArticleDraftConflictError = ApolloAPI.Object(
    typename: "ArticleDraftConflictError",
    implementedInterfaces: [],
    keyFields: nil
  )
}