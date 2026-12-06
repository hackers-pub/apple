// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Unions {
  /// Result of unregistering a push notification target. Successful responses report whether a matching target was removed; invalid input and authentication failures are returned as typed errors.
  nonisolated static let UnregisterPushNotificationTargetResult = Union(
    name: "UnregisterPushNotificationTargetResult",
    possibleTypes: [
      HackersPub.Objects.InvalidInputError.self,
      HackersPub.Objects.NotAuthenticatedError.self,
      HackersPub.Objects.UnregisterPushNotificationTargetPayload.self
    ]
  )
}