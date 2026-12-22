// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct ActorFollowersQuery: GraphQLQuery {
    public static let operationName: String = "ActorFollowersQuery"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"query ActorFollowersQuery($id: ID!, $first: Int, $after: String) { node(id: $id) { __typename ... on Actor { id followers(first: $first, after: $after) { __typename totalCount edges { __typename cursor accepted node { __typename ...ActorFields ...RelationshipFields isViewer } } pageInfo { __typename hasNextPage endCursor } } } } }"#,
        fragments: [ActorFields.self, RelationshipFields.self]
      ))

    public var id: ID
    public var first: GraphQLNullable<Int32>
    public var after: GraphQLNullable<String>

    public init(
      id: ID,
      first: GraphQLNullable<Int32>,
      after: GraphQLNullable<String>
    ) {
      self.id = id
      self.first = first
      self.after = after
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "id": id,
      "first": first,
      "after": after
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Query }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("node", Node?.self, arguments: ["id": .variable("id")]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        ActorFollowersQuery.Data.self
      ] }

      /// Look up a node using its opaque global ID. Returns `null` for a post that has been deleted; other loading failures are reported as errors.
      public var node: Node? { __data["node"] }

      /// Node
      ///
      /// Parent Type: `Node`
      nonisolated public struct Node: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Node }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .inlineFragment(AsActor.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          ActorFollowersQuery.Data.Node.self
        ] }

        public var asActor: AsActor? { _asInlineFragment() }

        /// Node.AsActor
        ///
        /// Parent Type: `Actor`
        nonisolated public struct AsActor: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = ActorFollowersQuery.Data.Node
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("id", HackersPub.ID.self),
            .field("followers", Followers.self, arguments: [
              "first": .variable("first"),
              "after": .variable("after")
            ]),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            ActorFollowersQuery.Data.Node.self,
            ActorFollowersQuery.Data.Node.AsActor.self
          ] }

          public var id: HackersPub.ID { __data["id"] }
          /// This actor's followers (accepted follows only). Ordered so that the followers the authenticated viewer also follows ("followers you know") come first, then the rest most recently followed first; for an unauthenticated viewer there are no mutual followers, so it is simply most recent first. `totalCount` counts every accepted follower regardless of viewer.
          public var followers: Followers { __data["followers"] }

          /// Node.AsActor.Followers
          ///
          /// Parent Type: `ActorFollowersConnection`
          nonisolated public struct Followers: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ActorFollowersConnection }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("totalCount", Int.self),
              .field("edges", [Edge].self),
              .field("pageInfo", PageInfo.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              ActorFollowersQuery.Data.Node.AsActor.Followers.self
            ] }

            public var totalCount: Int { __data["totalCount"] }
            public var edges: [Edge] { __data["edges"] }
            public var pageInfo: PageInfo { __data["pageInfo"] }

            /// Node.AsActor.Followers.Edge
            ///
            /// Parent Type: `ActorFollowersConnectionEdge`
            nonisolated public struct Edge: HackersPub.SelectionSet {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ActorFollowersConnectionEdge }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("__typename", String.self),
                .field("cursor", String.self),
                .field("accepted", HackersPub.DateTime?.self),
                .field("node", Node.self),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                ActorFollowersQuery.Data.Node.AsActor.Followers.Edge.self
              ] }

              public var cursor: String { __data["cursor"] }
              public var accepted: HackersPub.DateTime? { __data["accepted"] }
              public var node: Node { __data["node"] }

              /// Node.AsActor.Followers.Edge.Node
              ///
              /// Parent Type: `Actor`
              nonisolated public struct Node: HackersPub.SelectionSet {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("__typename", String.self),
                  .field("isViewer", Bool.self),
                  .fragment(ActorFields.self),
                  .fragment(RelationshipFields.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  ActorFollowersQuery.Data.Node.AsActor.Followers.Edge.Node.self,
                  ActorFields.self,
                  RelationshipFields.self
                ] }

                /// True if this actor belongs to the selected viewer account. Always false for unauthenticated requests. Pass `actingAccountId` to compare against an organization account managed by the authenticated viewer.
                public var isViewer: Bool { __data["isViewer"] }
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

            /// Node.AsActor.Followers.PageInfo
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
                ActorFollowersQuery.Data.Node.AsActor.Followers.PageInfo.self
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