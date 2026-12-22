// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct PublishArticleDraftMutation: GraphQLMutation {
    public static let operationName: String = "PublishArticleDraftMutation"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"mutation PublishArticleDraftMutation($id: ID!, $slug: String!, $language: Locale!, $allowLlmTranslation: Boolean, $revision: Int) { publishArticleDraft( input: { id: $id slug: $slug language: $language allowLlmTranslation: $allowLlmTranslation revision: $revision } ) { __typename ... on PublishArticleDraftPayload { article { __typename id name url } deletedDraftId } ... on InvalidInputError { inputPath } ... on NotAuthenticatedError { notAuthenticated } ... on ArticleDraftConflictError { currentRevision } ... on ActorSuspendedError { suspendedUntil } ... on OrganizationPermissionError { message } } }"#
      ))

    public var id: ID
    public var slug: String
    public var language: Locale
    public var allowLlmTranslation: GraphQLNullable<Bool>
    public var revision: GraphQLNullable<Int32>

    public init(
      id: ID,
      slug: String,
      language: Locale,
      allowLlmTranslation: GraphQLNullable<Bool>,
      revision: GraphQLNullable<Int32>
    ) {
      self.id = id
      self.slug = slug
      self.language = language
      self.allowLlmTranslation = allowLlmTranslation
      self.revision = revision
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "id": id,
      "slug": slug,
      "language": language,
      "allowLlmTranslation": allowLlmTranslation,
      "revision": revision
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Mutation }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("publishArticleDraft", PublishArticleDraft.self, arguments: ["input": [
          "id": .variable("id"),
          "slug": .variable("slug"),
          "language": .variable("language"),
          "allowLlmTranslation": .variable("allowLlmTranslation"),
          "revision": .variable("revision")
        ]]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        PublishArticleDraftMutation.Data.self
      ] }

      /// Publish an article draft as its owning workspace account, deleting the draft and sending an ActivityPub `Create` activity. An optional `revision` rejects a concurrent edit, and `attributionMode` with `attributionAccountId` choose the credited co-author for an organization draft. Requires authentication.
      public var publishArticleDraft: PublishArticleDraft { __data["publishArticleDraft"] }

      /// PublishArticleDraft
      ///
      /// Parent Type: `PublishArticleDraftResult`
      nonisolated public struct PublishArticleDraft: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Unions.PublishArticleDraftResult }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .inlineFragment(AsPublishArticleDraftPayload.self),
          .inlineFragment(AsInvalidInputError.self),
          .inlineFragment(AsNotAuthenticatedError.self),
          .inlineFragment(AsArticleDraftConflictError.self),
          .inlineFragment(AsActorSuspendedError.self),
          .inlineFragment(AsOrganizationPermissionError.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          PublishArticleDraftMutation.Data.PublishArticleDraft.self
        ] }

        public var asPublishArticleDraftPayload: AsPublishArticleDraftPayload? { _asInlineFragment() }
        public var asInvalidInputError: AsInvalidInputError? { _asInlineFragment() }
        public var asNotAuthenticatedError: AsNotAuthenticatedError? { _asInlineFragment() }
        public var asArticleDraftConflictError: AsArticleDraftConflictError? { _asInlineFragment() }
        public var asActorSuspendedError: AsActorSuspendedError? { _asInlineFragment() }
        public var asOrganizationPermissionError: AsOrganizationPermissionError? { _asInlineFragment() }

        /// PublishArticleDraft.AsPublishArticleDraftPayload
        ///
        /// Parent Type: `PublishArticleDraftPayload`
        nonisolated public struct AsPublishArticleDraftPayload: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = PublishArticleDraftMutation.Data.PublishArticleDraft
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PublishArticleDraftPayload }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("article", Article.self),
            .field("deletedDraftId", HackersPub.ID.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PublishArticleDraftMutation.Data.PublishArticleDraft.self,
            PublishArticleDraftMutation.Data.PublishArticleDraft.AsPublishArticleDraftPayload.self
          ] }

          public var article: Article { __data["article"] }
          public var deletedDraftId: HackersPub.ID { __data["deletedDraftId"] }

          /// PublishArticleDraft.AsPublishArticleDraftPayload.Article
          ///
          /// Parent Type: `Article`
          nonisolated public struct Article: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Article }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("id", HackersPub.ID.self),
              .field("name", String?.self),
              .field("url", HackersPub.URL?.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              PublishArticleDraftMutation.Data.PublishArticleDraft.AsPublishArticleDraftPayload.Article.self
            ] }

            public var id: HackersPub.ID { __data["id"] }
            /// The post's title. Non-null for `Article`s and local poll `Question`s; `null` for `Note`s and boost wrappers.  `null` when the post is censored or its author is hidden by a moderation sanction (or it is a boost wrapper of such a post, whose title it copies) and the viewer is neither the content's author nor a moderator.
            public var name: String? { __data["name"] }
            /// The canonical, human-readable URL of this post. For source-backed local posts the path encodes the local source identifier: `Note.sourceId` for notes, `Article.publishedYear` + `Article.slug` for articles, and `Question.sourceId` for questions. It does not encode `Post.uuid`. For federated remote posts and local share wrappers (boosts) this is whatever URL the originating instance advertised (copied from the shared post in the boost case) and is unrelated to the wrapper's own row PK. Prefer this field over hand-building a path from `Post.uuid`: `uuid` is the row PK and does not match the path here for source-backed local posts.  `null` when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the content's author nor a moderator, EXCEPT for a local post (whose own permalink renders the notice): a boost wrapper's URL mirrors the boosted post's, and a remote post's URL points at the uncensored copy on its origin instance, so both are hidden.
            public var url: HackersPub.URL? { __data["url"] }
          }
        }

        /// PublishArticleDraft.AsInvalidInputError
        ///
        /// Parent Type: `InvalidInputError`
        nonisolated public struct AsInvalidInputError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = PublishArticleDraftMutation.Data.PublishArticleDraft
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.InvalidInputError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("inputPath", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PublishArticleDraftMutation.Data.PublishArticleDraft.self,
            PublishArticleDraftMutation.Data.PublishArticleDraft.AsInvalidInputError.self
          ] }

          public var inputPath: String { __data["inputPath"] }
        }

        /// PublishArticleDraft.AsNotAuthenticatedError
        ///
        /// Parent Type: `NotAuthenticatedError`
        nonisolated public struct AsNotAuthenticatedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = PublishArticleDraftMutation.Data.PublishArticleDraft
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.NotAuthenticatedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("notAuthenticated", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PublishArticleDraftMutation.Data.PublishArticleDraft.self,
            PublishArticleDraftMutation.Data.PublishArticleDraft.AsNotAuthenticatedError.self
          ] }

          public var notAuthenticated: String { __data["notAuthenticated"] }
        }

        /// PublishArticleDraft.AsArticleDraftConflictError
        ///
        /// Parent Type: `ArticleDraftConflictError`
        nonisolated public struct AsArticleDraftConflictError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = PublishArticleDraftMutation.Data.PublishArticleDraft
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ArticleDraftConflictError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("currentRevision", Int.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PublishArticleDraftMutation.Data.PublishArticleDraft.self,
            PublishArticleDraftMutation.Data.PublishArticleDraft.AsArticleDraftConflictError.self
          ] }

          /// The revision currently stored on the server.
          public var currentRevision: Int { __data["currentRevision"] }
        }

        /// PublishArticleDraft.AsActorSuspendedError
        ///
        /// Parent Type: `ActorSuspendedError`
        nonisolated public struct AsActorSuspendedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = PublishArticleDraftMutation.Data.PublishArticleDraft
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ActorSuspendedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("suspendedUntil", HackersPub.DateTime?.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PublishArticleDraftMutation.Data.PublishArticleDraft.self,
            PublishArticleDraftMutation.Data.PublishArticleDraft.AsActorSuspendedError.self
          ] }

          /// When the suspension ends, or `null` for a permanent suspension.
          public var suspendedUntil: HackersPub.DateTime? { __data["suspendedUntil"] }
        }

        /// PublishArticleDraft.AsOrganizationPermissionError
        ///
        /// Parent Type: `OrganizationPermissionError`
        nonisolated public struct AsOrganizationPermissionError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = PublishArticleDraftMutation.Data.PublishArticleDraft
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.OrganizationPermissionError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("message", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PublishArticleDraftMutation.Data.PublishArticleDraft.self,
            PublishArticleDraftMutation.Data.PublishArticleDraft.AsOrganizationPermissionError.self
          ] }

          /// Human-readable diagnostic. Use `__typename` for stable branching.
          public var message: String { __data["message"] }
        }
      }
    }
  }

}