// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct ReactionReactorsQuery: GraphQLQuery {
    public static let operationName: String = "ReactionReactorsQuery"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"query ReactionReactorsQuery($id: ID!, $emoji: String, $customEmojiId: ID, $first: Int, $after: String) { node(id: $id) { __typename ... on Post { id reactionGroup(emoji: $emoji, customEmojiId: $customEmojiId) { __typename reactors(first: $first, after: $after) { __typename totalCount viewerHasReacted edges { __typename cursor node { __typename ...ActorFields } } pageInfo { __typename hasNextPage endCursor } } } } } }"#,
        fragments: [ActorFields.self]
      ))

    public var id: ID
    public var emoji: GraphQLNullable<String>
    public var customEmojiId: GraphQLNullable<ID>
    public var first: GraphQLNullable<Int32>
    public var after: GraphQLNullable<String>

    public init(
      id: ID,
      emoji: GraphQLNullable<String>,
      customEmojiId: GraphQLNullable<ID>,
      first: GraphQLNullable<Int32>,
      after: GraphQLNullable<String>
    ) {
      self.id = id
      self.emoji = emoji
      self.customEmojiId = customEmojiId
      self.first = first
      self.after = after
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "id": id,
      "emoji": emoji,
      "customEmojiId": customEmojiId,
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
        ReactionReactorsQuery.Data.self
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
          .inlineFragment(AsPost.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          ReactionReactorsQuery.Data.Node.self
        ] }

        public var asPost: AsPost? { _asInlineFragment() }

        /// Node.AsPost
        ///
        /// Parent Type: `Post`
        nonisolated public struct AsPost: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = ReactionReactorsQuery.Data.Node
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Post }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("id", HackersPub.ID.self),
            .field("reactionGroup", ReactionGroup?.self, arguments: [
              "emoji": .variable("emoji"),
              "customEmojiId": .variable("customEmojiId")
            ]),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            ReactionReactorsQuery.Data.Node.self,
            ReactionReactorsQuery.Data.Node.AsPost.self
          ] }

          public var id: HackersPub.ID { __data["id"] }
          public var reactionGroup: ReactionGroup? { __data["reactionGroup"] }

          /// Node.AsPost.ReactionGroup
          ///
          /// Parent Type: `ReactionGroup`
          nonisolated public struct ReactionGroup: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.ReactionGroup }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("reactors", Reactors.self, arguments: [
                "first": .variable("first"),
                "after": .variable("after")
              ]),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              ReactionReactorsQuery.Data.Node.AsPost.ReactionGroup.self
            ] }

            public var reactors: Reactors { __data["reactors"] }

            /// Node.AsPost.ReactionGroup.Reactors
            ///
            /// Parent Type: `ReactionGroupReactorsConnection`
            nonisolated public struct Reactors: HackersPub.SelectionSet {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ReactionGroupReactorsConnection }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("__typename", String.self),
                .field("totalCount", Int.self),
                .field("viewerHasReacted", Bool.self),
                .field("edges", [Edge].self),
                .field("pageInfo", PageInfo.self),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                ReactionReactorsQuery.Data.Node.AsPost.ReactionGroup.Reactors.self
              ] }

              public var totalCount: Int { __data["totalCount"] }
              /// Whether the selected viewer account reacted with this reaction group's emoji. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
              public var viewerHasReacted: Bool { __data["viewerHasReacted"] }
              public var edges: [Edge] { __data["edges"] }
              public var pageInfo: PageInfo { __data["pageInfo"] }

              /// Node.AsPost.ReactionGroup.Reactors.Edge
              ///
              /// Parent Type: `ReactionGroupReactorsConnectionEdge`
              nonisolated public struct Edge: HackersPub.SelectionSet {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ReactionGroupReactorsConnectionEdge }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("__typename", String.self),
                  .field("cursor", String.self),
                  .field("node", Node.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  ReactionReactorsQuery.Data.Node.AsPost.ReactionGroup.Reactors.Edge.self
                ] }

                public var cursor: String { __data["cursor"] }
                public var node: Node { __data["node"] }

                /// Node.AsPost.ReactionGroup.Reactors.Edge.Node
                ///
                /// Parent Type: `Actor`
                nonisolated public struct Node: HackersPub.SelectionSet {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("__typename", String.self),
                    .fragment(ActorFields.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    ReactionReactorsQuery.Data.Node.AsPost.ReactionGroup.Reactors.Edge.Node.self,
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
              }

              /// Node.AsPost.ReactionGroup.Reactors.PageInfo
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
                  ReactionReactorsQuery.Data.Node.AsPost.ReactionGroup.Reactors.PageInfo.self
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

}