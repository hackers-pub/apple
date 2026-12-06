// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Unions {
  /// Result of registering a push notification target. Successful responses return the stored target; invalid input and authentication failures are returned as typed errors.
  nonisolated static let RegisterPushNotificationTargetResult = Union(
    name: "RegisterPushNotificationTargetResult",
    possibleTypes: [
      HackersPub.Objects.InvalidInputError.self,
      HackersPub.Objects.NotAuthenticatedError.self,
      HackersPub.Objects.RegisterPushNotificationTargetPayload.self
    ]
  )
}