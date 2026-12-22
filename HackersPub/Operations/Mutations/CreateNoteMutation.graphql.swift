// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct CreateNoteMutation: GraphQLMutation {
    public static let operationName: String = "CreateNoteMutation"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"mutation CreateNoteMutation($content: Markdown!, $language: Locale!, $visibility: PostVisibility!, $media: [CreateNoteMediumInput!] = [], $replyTargetId: ID, $quotedPostId: ID, $quotePolicy: QuotePolicy) { createNote( input: { content: $content language: $language visibility: $visibility media: $media replyTargetId: $replyTargetId quotedPostId: $quotedPostId quotePolicy: $quotePolicy } ) { __typename ... on CreateNotePayload { note { __typename id content published } } ... on InvalidInputError { inputPath } ... on NotAuthenticatedError { notAuthenticated } ... on ActorSuspendedError { suspendedUntil } ... on OrganizationPermissionError { message } } }"#
      ))

    public var content: Markdown
    public var language: Locale
    public var visibility: GraphQLEnum<PostVisibility>
    public var media: GraphQLNullable<[CreateNoteMediumInput]>
    public var replyTargetId: GraphQLNullable<ID>
    public var quotedPostId: GraphQLNullable<ID>
    public var quotePolicy: GraphQLNullable<GraphQLEnum<QuotePolicy>>

    public init(
      content: Markdown,
      language: Locale,
      visibility: GraphQLEnum<PostVisibility>,
      media: GraphQLNullable<[CreateNoteMediumInput]> = [],
      replyTargetId: GraphQLNullable<ID>,
      quotedPostId: GraphQLNullable<ID>,
      quotePolicy: GraphQLNullable<GraphQLEnum<QuotePolicy>>
    ) {
      self.content = content
      self.language = language
      self.visibility = visibility
      self.media = media
      self.replyTargetId = replyTargetId
      self.quotedPostId = quotedPostId
      self.quotePolicy = quotePolicy
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "content": content,
      "language": language,
      "visibility": visibility,
      "media": media,
      "replyTargetId": replyTargetId,
      "quotedPostId": quotedPostId,
      "quotePolicy": quotePolicy
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Mutation }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("createNote", CreateNote.self, arguments: ["input": [
          "content": .variable("content"),
          "language": .variable("language"),
          "visibility": .variable("visibility"),
          "media": .variable("media"),
          "replyTargetId": .variable("replyTargetId"),
          "quotedPostId": .variable("quotedPostId"),
          "quotePolicy": .variable("quotePolicy")
        ]]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        CreateNoteMutation.Data.self
      ] }

      public var createNote: CreateNote { __data["createNote"] }

      /// CreateNote
      ///
      /// Parent Type: `CreateNoteResult`
      nonisolated public struct CreateNote: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Unions.CreateNoteResult }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .inlineFragment(AsCreateNotePayload.self),
          .inlineFragment(AsInvalidInputError.self),
          .inlineFragment(AsNotAuthenticatedError.self),
          .inlineFragment(AsActorSuspendedError.self),
          .inlineFragment(AsOrganizationPermissionError.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          CreateNoteMutation.Data.CreateNote.self
        ] }

        public var asCreateNotePayload: AsCreateNotePayload? { _asInlineFragment() }
        public var asInvalidInputError: AsInvalidInputError? { _asInlineFragment() }
        public var asNotAuthenticatedError: AsNotAuthenticatedError? { _asInlineFragment() }
        public var asActorSuspendedError: AsActorSuspendedError? { _asInlineFragment() }
        public var asOrganizationPermissionError: AsOrganizationPermissionError? { _asInlineFragment() }

        /// CreateNote.AsCreateNotePayload
        ///
        /// Parent Type: `CreateNotePayload`
        nonisolated public struct AsCreateNotePayload: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = CreateNoteMutation.Data.CreateNote
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.CreateNotePayload }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("note", Note.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            CreateNoteMutation.Data.CreateNote.self,
            CreateNoteMutation.Data.CreateNote.AsCreateNotePayload.self
          ] }

          public var note: Note { __data["note"] }

          /// CreateNote.AsCreateNotePayload.Note
          ///
          /// Parent Type: `Note`
          nonisolated public struct Note: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Note }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("id", HackersPub.ID.self),
              .field("content", HackersPub.HTML.self),
              .field("published", HackersPub.DateTime.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              CreateNoteMutation.Data.CreateNote.AsCreateNotePayload.Note.self
            ] }

            public var id: HackersPub.ID { __data["id"] }
            /// The post's full HTML content, with custom emoji shortcodes rendered as `<img>` elements and external links annotated with `target="_blank"`. Boost wrappers copy the boosted post's content; prefer `sharedPost.content`.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
            public var content: HackersPub.HTML { __data["content"] }
            public var published: HackersPub.DateTime { __data["published"] }
          }
        }

        /// CreateNote.AsInvalidInputError
        ///
        /// Parent Type: `InvalidInputError`
        nonisolated public struct AsInvalidInputError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = CreateNoteMutation.Data.CreateNote
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.InvalidInputError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("inputPath", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            CreateNoteMutation.Data.CreateNote.self,
            CreateNoteMutation.Data.CreateNote.AsInvalidInputError.self
          ] }

          public var inputPath: String { __data["inputPath"] }
        }

        /// CreateNote.AsNotAuthenticatedError
        ///
        /// Parent Type: `NotAuthenticatedError`
        nonisolated public struct AsNotAuthenticatedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = CreateNoteMutation.Data.CreateNote
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.NotAuthenticatedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("notAuthenticated", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            CreateNoteMutation.Data.CreateNote.self,
            CreateNoteMutation.Data.CreateNote.AsNotAuthenticatedError.self
          ] }

          public var notAuthenticated: String { __data["notAuthenticated"] }
        }

        /// CreateNote.AsActorSuspendedError
        ///
        /// Parent Type: `ActorSuspendedError`
        nonisolated public struct AsActorSuspendedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = CreateNoteMutation.Data.CreateNote
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ActorSuspendedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("suspendedUntil", HackersPub.DateTime?.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            CreateNoteMutation.Data.CreateNote.self,
            CreateNoteMutation.Data.CreateNote.AsActorSuspendedError.self
          ] }

          /// When the suspension ends, or `null` for a permanent suspension.
          public var suspendedUntil: HackersPub.DateTime? { __data["suspendedUntil"] }
        }

        /// CreateNote.AsOrganizationPermissionError
        ///
        /// Parent Type: `OrganizationPermissionError`
        nonisolated public struct AsOrganizationPermissionError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = CreateNoteMutation.Data.CreateNote
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.OrganizationPermissionError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("message", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            CreateNoteMutation.Data.CreateNote.self,
            CreateNoteMutation.Data.CreateNote.AsOrganizationPermissionError.self
          ] }

          /// Human-readable diagnostic. Use `__typename` for stable branching.
          public var message: String { __data["message"] }
        }
      }
    }
  }

}