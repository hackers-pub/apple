// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Objects {
  /// An append-only record of one committed invitation distribution. Each row is written in the same transaction as the balance change it describes. Failed attempts and duplicate task retries do not create new rows.
  nonisolated static let InvitationDistribution = ApolloAPI.Object(
    typename: "InvitationDistribution",
    implementedInterfaces: [HackersPub.Interfaces.Node.self],
    keyFields: nil
  )
}