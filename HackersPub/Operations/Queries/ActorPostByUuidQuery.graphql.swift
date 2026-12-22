// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct ActorPostByUuidQuery: GraphQLQuery {
    public static let operationName: String = "ActorPostByUuidQuery"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"query ActorPostByUuidQuery($handle: String!, $uuid: UUID!) { actorByHandle(handle: $handle, allowLocalHandle: true) { __typename postByUuid(uuid: $uuid) { __typename id } } }"#
      ))

    public var handle: String
    public var uuid: UUID

    public init(
      handle: String,
      uuid: UUID
    ) {
      self.handle = handle
      self.uuid = uuid
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "handle": handle,
      "uuid": uuid
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Query }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("actorByHandle", ActorByHandle?.self, arguments: [
          "handle": .variable("handle"),
          "allowLocalHandle": true
        ]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        ActorPostByUuidQuery.Data.self
      ] }

      /// Look up an actor by their fediverse handle (e.g., `@alice@mastodon.social` or `alice@hackers.pub`). For `user@host` handles not already in the local cache, triggers an outbound WebFinger + ActivityPub fetch and persists the result; this only happens for authenticated requests, since unauthenticated callers are not allowed to spawn outbound federation lookups.
      public var actorByHandle: ActorByHandle? { __data["actorByHandle"] }

      /// ActorByHandle
      ///
      /// Parent Type: `Actor`
      nonisolated public struct ActorByHandle: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("postByUuid", PostByUuid?.self, arguments: ["uuid": .variable("uuid")]),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          ActorPostByUuidQuery.Data.ActorByHandle.self
        ] }

        /// Look up one of this actor's posts by any of its UUIDs. Resolves a match against any of the three UUIDs a post can carry: `Post.uuid` (the post row's PK), `Note.sourceId` (= `noteSourceTable.id`, set on source-backed local notes and Questions), or the local article source's id. The canonical permalink in `Post.url` uses the source UUID for source-backed local posts, including local `Question`s. For posts without a local source row (federated remote posts and local share wrappers), the row PK is the lookup token. The OR-match here keeps both styles working. Returns `null` if no post matches or the post is not visible to the selected viewer account.
        public var postByUuid: PostByUuid? { __data["postByUuid"] }

        /// ActorByHandle.PostByUuid
        ///
        /// Parent Type: `Post`
        nonisolated public struct PostByUuid: HackersPub.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Post }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("id", HackersPub.ID.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            ActorPostByUuidQuery.Data.ActorByHandle.PostByUuid.self
          ] }

          public var id: HackersPub.ID { __data["id"] }
        }
      }
    }
  }

}