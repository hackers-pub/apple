// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Objects {
  /// A subscription that makes this instance's instance actor follow an ActivityPub relay. Once accepted, the relay can forward public posts to this instance and receives the initial `Create` for public local articles. Created via `subscribeRelay` and removed via `unsubscribeRelay`. Only moderators can read `RelaySubscription` values; it is purely server (instance) state and is not tied to any user account.
  nonisolated static let RelaySubscription = ApolloAPI.Object(
    typename: "RelaySubscription",
    implementedInterfaces: [HackersPub.Interfaces.Node.self],
    keyFields: nil
  )
}