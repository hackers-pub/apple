// @generated
// This file was automatically generated and should not be edited.

@_spi(Internal) import ApolloAPI

public extension HackersPub {
  /// Controls who may embed this post as a quote in their own posts. Applies to both local and federated clients; cross-instance requests from restricted actors result in a `QuoteTargetState` on the quoting post.
  nonisolated enum QuotePolicy: String, EnumType {
    /// Anyone (followers and non-followers alike) may quote.
    case everyone = "EVERYONE"
    /// Only the post author's approved followers may quote. Non-followers' quote attempts are denied.
    case followers = "FOLLOWERS"
    /// Only the post author may quote their own post. Effectively disables quoting by others.
    case `self` = "SELF"
  }

}