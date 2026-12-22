// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct ActorFields: HackersPub.SelectionSet, Fragment {
    public static var fragmentDefinition: StaticString {
      #"fragment ActorFields on Actor { __typename id name rawName handle avatarUrl }"#
    }

    @_spi(Unsafe) public let __data: DataDict
    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

    @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
    @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
      .field("__typename", String.self),
      .field("id", HackersPub.ID.self),
      .field("name", HackersPub.HTML?.self),
      .field("rawName", String?.self),
      .field("handle", String.self),
      .field("avatarUrl", HackersPub.URL.self),
    ] }
    @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
      ActorFields.self
    ] }

    public var id: HackersPub.ID { __data["id"] }
    /// The actor's display name rendered as HTML, with custom emoji shortcodes replaced by inline `<img>` elements. `null` when the actor has no display name set, or is permanently suspended (banned) and the viewer is neither the actor nor a moderator.
    public var name: HackersPub.HTML? { __data["name"] }
    /// The actor's display name as a plain string, before custom emoji shortcodes are replaced with `<img>` tags. Use `name` instead when rendering to HTML.  `null` when the actor has no display name, or is permanently suspended (banned) and the viewer is neither the actor nor a moderator.
    public var rawName: String? { __data["rawName"] }
    /// Full fediverse handle in `@username@host` format, ready to use in @-mentions across the fediverse.
    public var handle: String { __data["handle"] }
    /// URL of the actor's avatar image. Falls back to a Gravatar URL derived from the account's email for local actors without an uploaded avatar.  Replaced with the anonymous placeholder avatar when the actor is permanently suspended (banned) and the viewer is neither the actor nor a moderator.
    public var avatarUrl: HackersPub.URL { __data["avatarUrl"] }
  }

}