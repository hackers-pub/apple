// @generated
// This file was automatically generated and should not be edited.

@_spi(Internal) import ApolloAPI

public extension HackersPub {
  /// The selected viewer account's follow relationship to an `Actor`. Use this instead of `viewerFollows` when pending follow requests need a distinct UI state.
  nonisolated enum ViewerFollowState: String, EnumType {
    /// The selected viewer account follows this `Actor`; the follow row has a non-`null` `accepted` timestamp.
    case accepted = "ACCEPTED"
    /// The selected viewer account has no follow row for this `Actor`.
    case none = "NONE"
    /// The selected viewer account sent a `Follow` and is waiting for an `Accept` or `Reject` from a remote actor.
    case pending = "PENDING"
  }

}