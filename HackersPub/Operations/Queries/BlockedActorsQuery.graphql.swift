// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct BlockedActorsQuery: GraphQLQuery {
    public static let operationName: String = "BlockedActorsQuery"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"query BlockedActorsQuery($first: Int, $after: String) { viewer { __typename id actor { __typename id blockedActors(first: $first, after: $after) { __typename edges { __typename cursor node { __typename ...ActorFields ...RelationshipFields } } pageInfo { __typename hasNextPage endCursor } } } } }"#,
        fragments: [ActorFields.self, RelationshipFields.self]
      ))

    public var first: GraphQLNullable<Int32>
    public var after: GraphQLNullable<String>

    public init(
      first: GraphQLNullable<Int32>,
      after: GraphQLNullable<String>
    ) {
      self.first = first
      self.after = after
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "first": first,
      "after": after
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Query }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("viewer", Viewer?.self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        BlockedActorsQuery.Data.self
      ] }

      /// The `Account` of the currently authenticated user, or `null` when not authenticated. Use this as the entry point for all viewer-specific data (notifications, drafts, settings).
      public var viewer: Viewer? { __data["viewer"] }

      /// Viewer
      ///
      /// Parent Type: `Account`
      nonisolated public struct Viewer: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Account }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("id", HackersPub.ID.self),
          .field("actor", Actor.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          BlockedActorsQuery.Data.Viewer.self
        ] }

        public var id: HackersPub.ID { __data["id"] }
        /// The public ActivityPub identity for this account. All public data — name, bio, posts, followers — lives on the `Actor`. Use this to access fields that are visible to everyone.
        public var actor: Actor { __data["actor"] }

        /// Viewer.Actor
        ///
        /// Parent Type: `Actor`
        nonisolated public struct Actor: HackersPub.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("id", HackersPub.ID.self),
            .field("blockedActors", BlockedActors.self, arguments: [
              "first": .variable("first"),
              "after": .variable("after")
            ]),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            BlockedActorsQuery.Data.Viewer.Actor.self
          ] }

          public var id: HackersPub.ID { __data["id"] }
          /// Actors the authenticated viewer has blocked, most recently blocked first. Only readable for the viewer's own actor: querying another actor's `blockedActors` (or querying as a guest) yields an empty connection, since a block list is private. Use this to build a block-management view; the per-actor boolean check is `viewerBlocks`.
          public var blockedActors: BlockedActors { __data["blockedActors"] }

          /// Viewer.Actor.BlockedActors
          ///
          /// Parent Type: `ActorBlockedActorsConnection`
          nonisolated public struct BlockedActors: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ActorBlockedActorsConnection }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("edges", [Edge].self),
              .field("pageInfo", PageInfo.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              BlockedActorsQuery.Data.Viewer.Actor.BlockedActors.self
            ] }

            public var edges: [Edge] { __data["edges"] }
            public var pageInfo: PageInfo { __data["pageInfo"] }

            /// Viewer.Actor.BlockedActors.Edge
            ///
            /// Parent Type: `ActorBlockedActorsConnectionEdge`
            nonisolated public struct Edge: HackersPub.SelectionSet {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ActorBlockedActorsConnectionEdge }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("__typename", String.self),
                .field("cursor", String.self),
                .field("node", Node.self),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                BlockedActorsQuery.Data.Viewer.Actor.BlockedActors.Edge.self
              ] }

              public var cursor: String { __data["cursor"] }
              public var node: Node { __data["node"] }

              /// Viewer.Actor.BlockedActors.Edge.Node
              ///
              /// Parent Type: `Actor`
              nonisolated public struct Node: HackersPub.SelectionSet {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("__typename", String.self),
                  .fragment(ActorFields.self),
                  .fragment(RelationshipFields.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  BlockedActorsQuery.Data.Viewer.Actor.BlockedActors.Edge.Node.self,
                  ActorFields.self,
                  RelationshipFields.self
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
                /// Follow state from the selected viewer account to this actor. Pending remote follows return `PENDING` until an `Accept` or `Reject` arrives. Unauthenticated requests and the selected viewer actor themselves return `NONE`. Pass `actingAccountId` for an organization perspective.
                public var viewerFollowState: GraphQLEnum<HackersPub.ViewerFollowState> { __data["viewerFollowState"] }
                /// True if the selected viewer account has an accepted follow for this actor. Pending follow requests return `false`; use `viewerFollowState` to distinguish `PENDING` from `NONE`. Always false for unauthenticated requests or when the actor is the selected viewer actor themselves. Pass `actingAccountId` for an organization perspective.
                public var viewerFollows: Bool { __data["viewerFollows"] }
                /// True if this actor follows the selected viewer account. Always false for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
                public var followsViewer: Bool { __data["followsViewer"] }
                /// True if the selected viewer account has blocked this actor. Always false for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
                public var viewerBlocks: Bool { __data["viewerBlocks"] }

                public struct Fragments: FragmentContainer {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  public var actorFields: ActorFields { _toFragment() }
                  public var relationshipFields: RelationshipFields { _toFragment() }
                }
              }
            }

            /// Viewer.Actor.BlockedActors.PageInfo
            ///
            /// Parent Type: `PageInfo`
            nonisolated public struct PageInfo: HackersPub.SelectionSet {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PageInfo }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("__typename", String.self),
                .field("hasNextPage", Bool.self),
                .field("endCursor", String?.self),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                BlockedActorsQuery.Data.Viewer.Actor.BlockedActors.PageInfo.self
              ] }

              public var hasNextPage: Bool { __data["hasNextPage"] }
              public var endCursor: String? { __data["endCursor"] }
            }
          }
        }
      }
    }
  }

}