// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct ReportTargetQuery: GraphQLQuery {
    public static let operationName: String = "ReportTargetQuery"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"query ReportTargetQuery($id: ID!) { node(id: $id) { __typename ... on Actor { id local isViewer } ... on Post { id actor { __typename id local isViewer } } } }"#
      ))

    public var id: ID

    public init(id: ID) {
      self.id = id
    }

    @_spi(Unsafe) public var __variables: Variables? { ["id": id] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Query }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("node", Node?.self, arguments: ["id": .variable("id")]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        ReportTargetQuery.Data.self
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
          .inlineFragment(AsPost.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          ReportTargetQuery.Data.Node.self
        ] }

        public var asActor: AsActor? { _asInlineFragment() }
        public var asPost: AsPost? { _asInlineFragment() }

        /// Node.AsActor
        ///
        /// Parent Type: `Actor`
        nonisolated public struct AsActor: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = ReportTargetQuery.Data.Node
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("id", HackersPub.ID.self),
            .field("local", Bool.self),
            .field("isViewer", Bool.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            ReportTargetQuery.Data.Node.self,
            ReportTargetQuery.Data.Node.AsActor.self
          ] }

          public var id: HackersPub.ID { __data["id"] }
          /// True if this actor was created on this instance (has an associated local `Account`). False for actors fetched from remote fediverse instances via ActivityPub.
          public var local: Bool { __data["local"] }
          /// True if this actor belongs to the selected viewer account. Always false for unauthenticated requests. Pass `actingAccountId` to compare against an organization account managed by the authenticated viewer.
          public var isViewer: Bool { __data["isViewer"] }
        }

        /// Node.AsPost
        ///
        /// Parent Type: `Post`
        nonisolated public struct AsPost: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = ReportTargetQuery.Data.Node
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Post }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("id", HackersPub.ID.self),
            .field("actor", Actor.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            ReportTargetQuery.Data.Node.self,
            ReportTargetQuery.Data.Node.AsPost.self
          ] }

          public var id: HackersPub.ID { __data["id"] }
          /// The actor who authored or boosted this post.
          public var actor: Actor { __data["actor"] }

          /// Node.AsPost.Actor
          ///
          /// Parent Type: `Actor`
          nonisolated public struct Actor: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("id", HackersPub.ID.self),
              .field("local", Bool.self),
              .field("isViewer", Bool.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              ReportTargetQuery.Data.Node.AsPost.Actor.self
            ] }

            public var id: HackersPub.ID { __data["id"] }
            /// True if this actor was created on this instance (has an associated local `Account`). False for actors fetched from remote fediverse instances via ActivityPub.
            public var local: Bool { __data["local"] }
            /// True if this actor belongs to the selected viewer account. Always false for unauthenticated requests. Pass `actingAccountId` to compare against an organization account managed by the authenticated viewer.
            public var isViewer: Bool { __data["isViewer"] }
          }
        }
      }
    }
  }

}