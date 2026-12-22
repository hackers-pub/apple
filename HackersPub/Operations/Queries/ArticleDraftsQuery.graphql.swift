// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct ArticleDraftsQuery: GraphQLQuery {
    public static let operationName: String = "ArticleDraftsQuery"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"query ArticleDraftsQuery($after: String, $first: Int!) { viewer { __typename id articleDrafts(after: $after, first: $first) { __typename edges { __typename cursor node { __typename ...ArticleDraftFields } } pageInfo { __typename hasNextPage endCursor } } } }"#,
        fragments: [ArticleDraftFields.self]
      ))

    public var after: GraphQLNullable<String>
    public var first: Int32

    public init(
      after: GraphQLNullable<String>,
      first: Int32
    ) {
      self.after = after
      self.first = first
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "after": after,
      "first": first
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Query }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("viewer", Viewer?.self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        ArticleDraftsQuery.Data.self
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
          .field("articleDrafts", ArticleDrafts.self, arguments: [
            "after": .variable("after"),
            "first": .variable("first")
          ]),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          ArticleDraftsQuery.Data.Viewer.self
        ] }

        public var id: HackersPub.ID { __data["id"] }
        /// Unpublished article drafts owned by this workspace account, most recently updated first. This is the account's own personal drafts or, for an organization, the drafts shared with its accepted members. Visible only to the account holder and accepted organization members.
        public var articleDrafts: ArticleDrafts { __data["articleDrafts"] }

        /// Viewer.ArticleDrafts
        ///
        /// Parent Type: `AccountArticleDraftsConnection`
        nonisolated public struct ArticleDrafts: HackersPub.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.AccountArticleDraftsConnection }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("edges", [Edge].self),
            .field("pageInfo", PageInfo.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            ArticleDraftsQuery.Data.Viewer.ArticleDrafts.self
          ] }

          public var edges: [Edge] { __data["edges"] }
          public var pageInfo: PageInfo { __data["pageInfo"] }

          /// Viewer.ArticleDrafts.Edge
          ///
          /// Parent Type: `AccountArticleDraftsConnectionEdge`
          nonisolated public struct Edge: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.AccountArticleDraftsConnectionEdge }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("cursor", String.self),
              .field("node", Node.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              ArticleDraftsQuery.Data.Viewer.ArticleDrafts.Edge.self
            ] }

            public var cursor: String { __data["cursor"] }
            public var node: Node { __data["node"] }

            /// Viewer.ArticleDrafts.Edge.Node
            ///
            /// Parent Type: `ArticleDraft`
            nonisolated public struct Node: HackersPub.SelectionSet {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ArticleDraft }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("__typename", String.self),
                .fragment(ArticleDraftFields.self),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                ArticleDraftsQuery.Data.Viewer.ArticleDrafts.Edge.Node.self,
                ArticleDraftFields.self
              ] }

              public var id: HackersPub.ID { __data["id"] }
              public var uuid: HackersPub.UUID { __data["uuid"] }
              /// Optimistic concurrency token. Send it back as the `revision` input of `saveArticleDraft` (or `moveArticleDraftToOrganization` / `publishArticleDraft`) to update this exact version; a mismatch is reported as `ArticleDraftConflictError` instead of overwriting.
              public var revision: Int { __data["revision"] }
              public var title: String { __data["title"] }
              public var content: HackersPub.Markdown { __data["content"] }
              /// The rendered HTML of the draft's markdown content. Draft media are resolved to their object storage URLs; note that those URLs are not access-controlled beyond being hard to guess, so a shared URL keeps working for anyone who already has it.
              public var contentHtml: HackersPub.HTML { __data["contentHtml"] }
              public var tags: [String] { __data["tags"] }
              public var created: HackersPub.DateTime { __data["created"] }
              public var updated: HackersPub.DateTime { __data["updated"] }

              public struct Fragments: FragmentContainer {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public var articleDraftFields: ArticleDraftFields { _toFragment() }
              }
            }
          }

          /// Viewer.ArticleDrafts.PageInfo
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
              ArticleDraftsQuery.Data.Viewer.ArticleDrafts.PageInfo.self
            ] }

            public var hasNextPage: Bool { __data["hasNextPage"] }
            public var endCursor: String? { __data["endCursor"] }
          }
        }
      }
    }
  }

}