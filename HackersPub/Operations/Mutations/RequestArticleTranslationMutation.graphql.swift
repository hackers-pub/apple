// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct RequestArticleTranslationMutation: GraphQLMutation {
    public static let operationName: String = "RequestArticleTranslationMutation"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"mutation RequestArticleTranslationMutation($articleId: ID!, $targetLanguage: Locale!) { requestArticleTranslation( input: { articleId: $articleId, targetLanguage: $targetLanguage } ) { __typename ... on RequestArticleTranslationPayload { article { __typename id contents(includeBeingTranslated: true, language: $targetLanguage) { __typename id language beingTranslated } } } ... on LlmTranslationNotAllowedError { reason } ... on InvalidInputError { inputPath } ... on NotAuthenticatedError { notAuthenticated } } }"#
      ))

    public var articleId: ID
    public var targetLanguage: Locale

    public init(
      articleId: ID,
      targetLanguage: Locale
    ) {
      self.articleId = articleId
      self.targetLanguage = targetLanguage
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "articleId": articleId,
      "targetLanguage": targetLanguage
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Mutation }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("requestArticleTranslation", RequestArticleTranslation.self, arguments: ["input": [
          "articleId": .variable("articleId"),
          "targetLanguage": .variable("targetLanguage")
        ]]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        RequestArticleTranslationMutation.Data.self
      ] }

      public var requestArticleTranslation: RequestArticleTranslation { __data["requestArticleTranslation"] }

      /// RequestArticleTranslation
      ///
      /// Parent Type: `RequestArticleTranslationResult`
      nonisolated public struct RequestArticleTranslation: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Unions.RequestArticleTranslationResult }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .inlineFragment(AsRequestArticleTranslationPayload.self),
          .inlineFragment(AsLlmTranslationNotAllowedError.self),
          .inlineFragment(AsInvalidInputError.self),
          .inlineFragment(AsNotAuthenticatedError.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          RequestArticleTranslationMutation.Data.RequestArticleTranslation.self
        ] }

        public var asRequestArticleTranslationPayload: AsRequestArticleTranslationPayload? { _asInlineFragment() }
        public var asLlmTranslationNotAllowedError: AsLlmTranslationNotAllowedError? { _asInlineFragment() }
        public var asInvalidInputError: AsInvalidInputError? { _asInlineFragment() }
        public var asNotAuthenticatedError: AsNotAuthenticatedError? { _asInlineFragment() }

        /// RequestArticleTranslation.AsRequestArticleTranslationPayload
        ///
        /// Parent Type: `RequestArticleTranslationPayload`
        nonisolated public struct AsRequestArticleTranslationPayload: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = RequestArticleTranslationMutation.Data.RequestArticleTranslation
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.RequestArticleTranslationPayload }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("article", Article.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            RequestArticleTranslationMutation.Data.RequestArticleTranslation.self,
            RequestArticleTranslationMutation.Data.RequestArticleTranslation.AsRequestArticleTranslationPayload.self
          ] }

          public var article: Article { __data["article"] }

          /// RequestArticleTranslation.AsRequestArticleTranslationPayload.Article
          ///
          /// Parent Type: `Article`
          nonisolated public struct Article: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Article }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("id", HackersPub.ID.self),
              .field("contents", [Content].self, arguments: [
                "includeBeingTranslated": true,
                "language": .variable("targetLanguage")
              ]),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              RequestArticleTranslationMutation.Data.RequestArticleTranslation.AsRequestArticleTranslationPayload.Article.self
            ] }

            public var id: HackersPub.ID { __data["id"] }
            /// All available language versions of this article's content. Pass `language` to get only the best-matching locale (BCP 47 negotiation). Pass `includeBeingTranslated: true` to also include language versions whose LLM translation is still in progress.  Empty when the article is censored or its author is hidden by a moderation sanction, and the viewer is neither its author nor a moderator.
            public var contents: [Content] { __data["contents"] }

            /// RequestArticleTranslation.AsRequestArticleTranslationPayload.Article.Content
            ///
            /// Parent Type: `ArticleContent`
            nonisolated public struct Content: HackersPub.SelectionSet {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ArticleContent }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("__typename", String.self),
                .field("id", HackersPub.ID.self),
                .field("language", HackersPub.Locale.self),
                .field("beingTranslated", Bool.self),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                RequestArticleTranslationMutation.Data.RequestArticleTranslation.AsRequestArticleTranslationPayload.Article.Content.self
              ] }

              public var id: HackersPub.ID { __data["id"] }
              /// BCP 47 language tag identifying this content version.
              public var language: HackersPub.Locale { __data["language"] }
              /// Whether an LLM translation into this language is currently in progress. When `true`, the content may be incomplete.
              public var beingTranslated: Bool { __data["beingTranslated"] }
            }
          }
        }

        /// RequestArticleTranslation.AsLlmTranslationNotAllowedError
        ///
        /// Parent Type: `LlmTranslationNotAllowedError`
        nonisolated public struct AsLlmTranslationNotAllowedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = RequestArticleTranslationMutation.Data.RequestArticleTranslation
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.LlmTranslationNotAllowedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("reason", GraphQLEnum<HackersPub.LlmTranslationNotAllowedReason>.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            RequestArticleTranslationMutation.Data.RequestArticleTranslation.self,
            RequestArticleTranslationMutation.Data.RequestArticleTranslation.AsLlmTranslationNotAllowedError.self
          ] }

          public var reason: GraphQLEnum<HackersPub.LlmTranslationNotAllowedReason> { __data["reason"] }
        }

        /// RequestArticleTranslation.AsInvalidInputError
        ///
        /// Parent Type: `InvalidInputError`
        nonisolated public struct AsInvalidInputError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = RequestArticleTranslationMutation.Data.RequestArticleTranslation
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.InvalidInputError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("inputPath", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            RequestArticleTranslationMutation.Data.RequestArticleTranslation.self,
            RequestArticleTranslationMutation.Data.RequestArticleTranslation.AsInvalidInputError.self
          ] }

          public var inputPath: String { __data["inputPath"] }
        }

        /// RequestArticleTranslation.AsNotAuthenticatedError
        ///
        /// Parent Type: `NotAuthenticatedError`
        nonisolated public struct AsNotAuthenticatedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = RequestArticleTranslationMutation.Data.RequestArticleTranslation
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.NotAuthenticatedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("notAuthenticated", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            RequestArticleTranslationMutation.Data.RequestArticleTranslation.self,
            RequestArticleTranslationMutation.Data.RequestArticleTranslation.AsNotAuthenticatedError.self
          ] }

          public var notAuthenticated: String { __data["notAuthenticated"] }
        }
      }
    }
  }

}