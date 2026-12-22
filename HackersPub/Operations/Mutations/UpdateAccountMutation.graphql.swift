// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct UpdateAccountMutation: GraphQLMutation {
    public static let operationName: String = "UpdateAccountMutation"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"mutation UpdateAccountMutation($id: ID!, $name: String, $bio: String, $avatarMediumId: UUID, $links: [AccountLinkInput!]) { updateAccount( input: { id: $id name: $name bio: $bio avatarMediumId: $avatarMediumId links: $links } ) { __typename account { __typename id username name bio avatarMediumId actor { __typename ...ActorFields } handle links { __typename id name url } } } }"#,
        fragments: [ActorFields.self]
      ))

    public var id: ID
    public var name: GraphQLNullable<String>
    public var bio: GraphQLNullable<String>
    public var avatarMediumId: GraphQLNullable<UUID>
    public var links: GraphQLNullable<[AccountLinkInput]>

    public init(
      id: ID,
      name: GraphQLNullable<String>,
      bio: GraphQLNullable<String>,
      avatarMediumId: GraphQLNullable<UUID>,
      links: GraphQLNullable<[AccountLinkInput]>
    ) {
      self.id = id
      self.name = name
      self.bio = bio
      self.avatarMediumId = avatarMediumId
      self.links = links
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "id": id,
      "name": name,
      "bio": bio,
      "avatarMediumId": avatarMediumId,
      "links": links
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Mutation }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("updateAccount", UpdateAccount.self, arguments: ["input": [
          "id": .variable("id"),
          "name": .variable("name"),
          "bio": .variable("bio"),
          "avatarMediumId": .variable("avatarMediumId"),
          "links": .variable("links")
        ]]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        UpdateAccountMutation.Data.self
      ] }

      public var updateAccount: UpdateAccount { __data["updateAccount"] }

      /// UpdateAccount
      ///
      /// Parent Type: `UpdateAccountPayload`
      nonisolated public struct UpdateAccount: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.UpdateAccountPayload }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("account", Account.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          UpdateAccountMutation.Data.UpdateAccount.self
        ] }

        public var account: Account { __data["account"] }

        /// UpdateAccount.Account
        ///
        /// Parent Type: `Account`
        nonisolated public struct Account: HackersPub.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Account }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("id", HackersPub.ID.self),
            .field("username", String.self),
            .field("name", String.self),
            .field("bio", HackersPub.Markdown.self),
            .field("avatarMediumId", HackersPub.UUID?.self),
            .field("actor", Actor.self),
            .field("handle", String.self),
            .field("links", [Link].self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            UpdateAccountMutation.Data.UpdateAccount.Account.self
          ] }

          public var id: HackersPub.ID { __data["id"] }
          public var username: String { __data["username"] }
          /// The account holder's display name.  Empty when the account is permanently suspended (banned) and the viewer is neither the account holder nor a moderator (mirrors the redacted `Actor`).
          public var name: String { __data["name"] }
          /// The account holder's profile bio in Markdown.  Empty when the account is permanently suspended (banned) and the viewer is neither the account holder nor a moderator.
          public var bio: HackersPub.Markdown { __data["bio"] }
          /// UUID of the medium used as this account's avatar.  `null` when the account is permanently suspended (banned) and the viewer is neither the account holder nor a moderator, so the real avatar medium cannot be resolved through `node(id:)`.
          public var avatarMediumId: HackersPub.UUID? { __data["avatarMediumId"] }
          /// The public ActivityPub identity for this account. All public data — name, bio, posts, followers — lives on the `Actor`. Use this to access fields that are visible to everyone.
          public var actor: Actor { __data["actor"] }
          /// Full fediverse handle including the instance host, e.g., @alice@hackers.pub. Suitable for display and for cross-instance @-mention targeting.
          public var handle: String { __data["handle"] }
          /// Profile links displayed on the account's public page, ordered by their display index. Links with a non-null `verified` timestamp have passed rel-me verification.  Empty when the account is permanently suspended (banned) and the viewer is neither the account holder nor a moderator, mirroring the suspended ActivityPub actor stub.
          public var links: [Link] { __data["links"] }

          /// UpdateAccount.Account.Actor
          ///
          /// Parent Type: `Actor`
          nonisolated public struct Actor: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .fragment(ActorFields.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              UpdateAccountMutation.Data.UpdateAccount.Account.Actor.self,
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

            public struct Fragments: FragmentContainer {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              public var actorFields: ActorFields { _toFragment() }
            }
          }

          /// UpdateAccount.Account.Link
          ///
          /// Parent Type: `AccountLink`
          nonisolated public struct Link: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.AccountLink }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("id", HackersPub.ID.self),
              .field("name", String.self),
              .field("url", HackersPub.URL.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              UpdateAccountMutation.Data.UpdateAccount.Account.Link.self
            ] }

            public var id: HackersPub.ID { __data["id"] }
            public var name: String { __data["name"] }
            public var url: HackersPub.URL { __data["url"] }
          }
        }
      }
    }
  }

}