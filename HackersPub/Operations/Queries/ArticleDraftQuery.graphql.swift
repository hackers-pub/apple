// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct ArticleDraftQuery: GraphQLQuery {
    public static let operationName: String = "ArticleDraftQuery"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"query ArticleDraftQuery($id: ID!) { articleDraft(id: $id) { __typename ...ArticleDraftFields } }"#,
        fragments: [ArticleDraftFields.self]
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
        .field("articleDraft", ArticleDraft?.self, arguments: ["id": .variable("id")]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        ArticleDraftQuery.Data.self
      ] }

      /// Look up an article draft by its global `id` or its `uuid`. Requires authentication; returns the draft only when the viewer owns it or is an accepted member of its owning organization. Returns `null` for missing and inaccessible drafts alike, so it never leaks the existence of another workspace's draft.
      public var articleDraft: ArticleDraft? { __data["articleDraft"] }

      /// ArticleDraft
      ///
      /// Parent Type: `ArticleDraft`
      nonisolated public struct ArticleDraft: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ArticleDraft }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .fragment(ArticleDraftFields.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          ArticleDraftQuery.Data.ArticleDraft.self,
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
  }

}