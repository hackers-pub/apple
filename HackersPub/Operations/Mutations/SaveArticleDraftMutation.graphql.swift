// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct SaveArticleDraftMutation: GraphQLMutation {
    public static let operationName: String = "SaveArticleDraftMutation"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"mutation SaveArticleDraftMutation($title: String!, $content: Markdown!, $tags: [String!]!, $id: ID, $uuid: UUID, $revision: Int) { saveArticleDraft( input: { title: $title content: $content tags: $tags id: $id uuid: $uuid revision: $revision } ) { __typename ... on SaveArticleDraftPayload { draft { __typename ...ArticleDraftFields } } ... on InvalidInputError { inputPath } ... on NotAuthenticatedError { notAuthenticated } ... on ArticleDraftConflictError { currentRevision } ... on OrganizationPermissionError { message } } }"#,
        fragments: [ArticleDraftFields.self]
      ))

    public var title: String
    public var content: Markdown
    public var tags: [String]
    public var id: GraphQLNullable<ID>
    public var uuid: GraphQLNullable<UUID>
    public var revision: GraphQLNullable<Int32>

    public init(
      title: String,
      content: Markdown,
      tags: [String],
      id: GraphQLNullable<ID>,
      uuid: GraphQLNullable<UUID>,
      revision: GraphQLNullable<Int32>
    ) {
      self.title = title
      self.content = content
      self.tags = tags
      self.id = id
      self.uuid = uuid
      self.revision = revision
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "title": title,
      "content": content,
      "tags": tags,
      "id": id,
      "uuid": uuid,
      "revision": revision
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Mutation }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("saveArticleDraft", SaveArticleDraft.self, arguments: ["input": [
          "title": .variable("title"),
          "content": .variable("content"),
          "tags": .variable("tags"),
          "id": .variable("id"),
          "uuid": .variable("uuid"),
          "revision": .variable("revision")
        ]]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        SaveArticleDraftMutation.Data.self
      ] }

      /// Create or update an article draft. Omit `id` and `uuid` to create a new draft. Pass `actingAccountId` to create it in an organization workspace you can post for, and `revision` to reject a concurrent edit with `ArticleDraftConflictError`. Requires authentication.
      public var saveArticleDraft: SaveArticleDraft { __data["saveArticleDraft"] }

      /// SaveArticleDraft
      ///
      /// Parent Type: `SaveArticleDraftResult`
      nonisolated public struct SaveArticleDraft: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Unions.SaveArticleDraftResult }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .inlineFragment(AsSaveArticleDraftPayload.self),
          .inlineFragment(AsInvalidInputError.self),
          .inlineFragment(AsNotAuthenticatedError.self),
          .inlineFragment(AsArticleDraftConflictError.self),
          .inlineFragment(AsOrganizationPermissionError.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          SaveArticleDraftMutation.Data.SaveArticleDraft.self
        ] }

        public var asSaveArticleDraftPayload: AsSaveArticleDraftPayload? { _asInlineFragment() }
        public var asInvalidInputError: AsInvalidInputError? { _asInlineFragment() }
        public var asNotAuthenticatedError: AsNotAuthenticatedError? { _asInlineFragment() }
        public var asArticleDraftConflictError: AsArticleDraftConflictError? { _asInlineFragment() }
        public var asOrganizationPermissionError: AsOrganizationPermissionError? { _asInlineFragment() }

        /// SaveArticleDraft.AsSaveArticleDraftPayload
        ///
        /// Parent Type: `SaveArticleDraftPayload`
        nonisolated public struct AsSaveArticleDraftPayload: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = SaveArticleDraftMutation.Data.SaveArticleDraft
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.SaveArticleDraftPayload }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("draft", Draft.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            SaveArticleDraftMutation.Data.SaveArticleDraft.self,
            SaveArticleDraftMutation.Data.SaveArticleDraft.AsSaveArticleDraftPayload.self
          ] }

          public var draft: Draft { __data["draft"] }

          /// SaveArticleDraft.AsSaveArticleDraftPayload.Draft
          ///
          /// Parent Type: `ArticleDraft`
          nonisolated public struct Draft: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ArticleDraft }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .fragment(ArticleDraftFields.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              SaveArticleDraftMutation.Data.SaveArticleDraft.AsSaveArticleDraftPayload.Draft.self,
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

        /// SaveArticleDraft.AsInvalidInputError
        ///
        /// Parent Type: `InvalidInputError`
        nonisolated public struct AsInvalidInputError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = SaveArticleDraftMutation.Data.SaveArticleDraft
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.InvalidInputError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("inputPath", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            SaveArticleDraftMutation.Data.SaveArticleDraft.self,
            SaveArticleDraftMutation.Data.SaveArticleDraft.AsInvalidInputError.self
          ] }

          public var inputPath: String { __data["inputPath"] }
        }

        /// SaveArticleDraft.AsNotAuthenticatedError
        ///
        /// Parent Type: `NotAuthenticatedError`
        nonisolated public struct AsNotAuthenticatedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = SaveArticleDraftMutation.Data.SaveArticleDraft
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.NotAuthenticatedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("notAuthenticated", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            SaveArticleDraftMutation.Data.SaveArticleDraft.self,
            SaveArticleDraftMutation.Data.SaveArticleDraft.AsNotAuthenticatedError.self
          ] }

          public var notAuthenticated: String { __data["notAuthenticated"] }
        }

        /// SaveArticleDraft.AsArticleDraftConflictError
        ///
        /// Parent Type: `ArticleDraftConflictError`
        nonisolated public struct AsArticleDraftConflictError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = SaveArticleDraftMutation.Data.SaveArticleDraft
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ArticleDraftConflictError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("currentRevision", Int.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            SaveArticleDraftMutation.Data.SaveArticleDraft.self,
            SaveArticleDraftMutation.Data.SaveArticleDraft.AsArticleDraftConflictError.self
          ] }

          /// The revision currently stored on the server.
          public var currentRevision: Int { __data["currentRevision"] }
        }

        /// SaveArticleDraft.AsOrganizationPermissionError
        ///
        /// Parent Type: `OrganizationPermissionError`
        nonisolated public struct AsOrganizationPermissionError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = SaveArticleDraftMutation.Data.SaveArticleDraft
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.OrganizationPermissionError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("message", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            SaveArticleDraftMutation.Data.SaveArticleDraft.self,
            SaveArticleDraftMutation.Data.SaveArticleDraft.AsOrganizationPermissionError.self
          ] }

          /// Human-readable diagnostic. Use `__typename` for stable branching.
          public var message: String { __data["message"] }
        }
      }
    }
  }

}