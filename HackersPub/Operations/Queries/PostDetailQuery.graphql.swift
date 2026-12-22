// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct PostDetailQuery: GraphQLQuery {
    public static let operationName: String = "PostDetailQuery"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"query PostDetailQuery($id: ID!, $repliesAfter: String) { node(id: $id) { __typename ... on Post { ...PostFields replyTarget { __typename ...PostFields } reactionDetails: reactionGroups { __typename ... on EmojiReactionGroup { emoji reactors(first: 20) { __typename edges { __typename node { __typename ...ActorFields } } pageInfo { __typename hasPreviousPage hasNextPage startCursor endCursor } totalCount viewerHasReacted } } ... on CustomEmojiReactionGroup { customEmoji { __typename id name imageUrl } reactors(first: 20) { __typename edges { __typename node { __typename ...ActorFields } } pageInfo { __typename hasPreviousPage hasNextPage startCursor endCursor } totalCount viewerHasReacted } } } replies(first: 20, after: $repliesAfter) { __typename edges { __typename cursor node { __typename ...PostFields } } pageInfo { __typename hasPreviousPage hasNextPage startCursor endCursor } } } ... on Article { uuid sourceId slug language allowLlmTranslation tags contents { __typename id language title content rawContent summary toc beingTranslated originalLanguage url } } } }"#,
        fragments: [ActorFields.self, PollFields.self, PostCoreFields.self, PostFields.self, PostMediumFields.self, QuotedPostFields.self]
      ))

    public var id: ID
    public var repliesAfter: GraphQLNullable<String>

    public init(
      id: ID,
      repliesAfter: GraphQLNullable<String>
    ) {
      self.id = id
      self.repliesAfter = repliesAfter
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "id": id,
      "repliesAfter": repliesAfter
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Query }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("node", Node?.self, arguments: ["id": .variable("id")]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        PostDetailQuery.Data.self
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
          .inlineFragment(AsArticle.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          PostDetailQuery.Data.Node.self
        ] }

        public var asPost: AsPost? { _asInlineFragment() }
        public var asArticle: AsArticle? { _asInlineFragment() }

        /// Node.AsPost
        ///
        /// Parent Type: `Post`
        nonisolated public struct AsPost: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = PostDetailQuery.Data.Node
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Post }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("replyTarget", ReplyTarget?.self),
            .field("reactionGroups", alias: "reactionDetails", [ReactionDetail].self),
            .field("replies", Replies.self, arguments: [
              "first": 20,
              "after": .variable("repliesAfter")
            ]),
            .fragment(PostFields.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PostDetailQuery.Data.Node.self,
            PostDetailQuery.Data.Node.AsPost.self,
            PostFields.self,
            PostCoreFields.self,
            QuotedPostFields.self
          ] }

          /// The post this post is a reply to. Returns `null` for top-level posts, unresolved parents, and parents hidden from the viewer (e.g., a followers-only post by an actor the viewer does not follow, or a post whose author is hidden by a moderation sanction), so a public reply cannot leak its private parent. A censored parent is still returned and self-redacts its content-bearing fields. Use `reply` to distinguish replies with no visible parent from top-level posts. Pass `actingAccountId` for an organization perspective, matching the perspective of the surrounding query.
          public var replyTarget: ReplyTarget? { __data["replyTarget"] }
          public var reactionDetails: [ReactionDetail] { __data["reactionDetails"] }
          /// Posts that are direct replies to this post, newest first. Censored replies, replies by actors whose content is hidden by a moderation sanction, and replies not visible to the selected viewer account (e.g., followers-only replies by actors the viewer does not follow) are excluded. Pass `actingAccountId` for an organization perspective.
          public var replies: Replies { __data["replies"] }
          /// The post being quoted inline. `null` for posts that are not quotes, when the quoting post is censored or its author is hidden by a moderation sanction and the viewer is neither its author nor a moderator (the quoted target is part of the censored content), and also when the quoted post is not visible to the viewer (e.g., a followers-only post the viewer does not follow), so a public quote cannot leak its private target.
          public var quotedPost: QuotedPost? { __data["quotedPost"] }
          /// The post being boosted. Non-null only for boost wrapper rows. When this is non-null, `content` is empty and `url` mirrors the shared post's URL.  `null` when the boost wrapper itself is censored, or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator (what was boosted is the censored content), and also when the boosted post is not visible to the viewer (e.g., a followers-only post the viewer does not follow), so a boost cannot leak its private target.
          public var sharedPost: SharedPost? { __data["sharedPost"] }
          /// Whether the selected viewer account has boosted this post. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
          public var viewerHasShared: Bool { __data["viewerHasShared"] }
          /// Whether the authenticated viewer has bookmarked this post. Always `false` for unauthenticated requests.
          public var viewerHasBookmarked: Bool { __data["viewerHasBookmarked"] }
          /// Whether the selected viewer account is allowed to boost this post, based on visibility and block state. A censored post cannot be boosted by anyone (including its author or a moderator), so this is `false` for censored posts. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
          public var viewerCanShare: Bool { __data["viewerCanShare"] }
          /// Whether the selected viewer account is allowed to quote this post, based on `quotePolicy`, visibility, and block state. A censored post cannot be quoted by anyone (including its author or a moderator), so this is `false` for censored posts. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
          public var viewerCanQuote: Bool { __data["viewerCanQuote"] }
          /// Whether the selected viewer account is allowed to reply to this post, based on visibility and block state. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
          public var viewerCanReply: Bool { __data["viewerCanReply"] }
          public var engagementStats: EngagementStats { __data["engagementStats"] }
          /// Actors explicitly @-mentioned in this post. Does not include implicit mentions (e.g., the author of the post being replied to). Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator, since the mention targets are part of the censored content.
          public var mentions: Mentions { __data["mentions"] }
          public var reactionGroups: [ReactionGroup] { __data["reactionGroups"] }
          public var id: HackersPub.ID { __data["id"] }
          /// The post's title. Non-null for `Article`s and local poll `Question`s; `null` for `Note`s and boost wrappers.  `null` when the post is censored or its author is hidden by a moderation sanction (or it is a boost wrapper of such a post, whose title it copies) and the viewer is neither the content's author nor a moderator.
          public var name: String? { __data["name"] }
          public var published: HackersPub.DateTime { __data["published"] }
          /// Author-provided or LLM-generated summary of the post. `null` when no summary has been set. For LLM summaries, check `ArticleContent.summary` and `summaryStarted` instead, as those are tracked per language on articles.  `null` when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
          public var summary: String? { __data["summary"] }
          /// The post's full HTML content, with custom emoji shortcodes rendered as `<img>` elements and external links annotated with `target="_blank"`. Boost wrappers copy the boosted post's content; prefer `sharedPost.content`.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
          public var content: HackersPub.HTML { __data["content"] }
          /// Plain-text excerpt of the post. Returns `summary` when its text is nonblank; otherwise falls back to the HTML content stripped of tags. Sensitive posts without a nonblank summary return an empty string so previews do not reveal their body without a content warning. For a truncated HTML preview, use `excerptHtml` instead.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post) and the viewer is neither the content's author nor a moderator.
          public var excerpt: String { __data["excerpt"] }
          /// The canonical, human-readable URL of this post. For source-backed local posts the path encodes the local source identifier: `Note.sourceId` for notes, `Article.publishedYear` + `Article.slug` for articles, and `Question.sourceId` for questions. It does not encode `Post.uuid`. For federated remote posts and local share wrappers (boosts) this is whatever URL the originating instance advertised (copied from the shared post in the boost case) and is unrelated to the wrapper's own row PK. Prefer this field over hand-building a path from `Post.uuid`: `uuid` is the row PK and does not match the path here for source-backed local posts.  `null` when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the content's author nor a moderator, EXCEPT for a local post (whose own permalink renders the notice): a boost wrapper's URL mirrors the boosted post's, and a remote post's URL points at the uncensored copy on its origin instance, so both are hidden.
          public var url: HackersPub.URL? { __data["url"] }
          /// The post's ActivityPub IRI, used as its canonical identifier in federation. For local posts this is an `/ap/…` endpoint; for remote posts it is whatever IRI the originating instance assigned. Prefer `url` for human-readable links.  When the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator, a remote IRI (or a boost wrapper's, whose `url` is also nulled) is replaced with the local permalink that renders the notice, so a `url ?? iri` fallback never leaks the uncensored origin. A local non-wrapper post keeps its own `/ap/…` IRI (it does not point outside this instance).
          public var iri: HackersPub.URL { __data["iri"] }
          /// Whether the post is marked as sensitive (NSFW). Clients should hide the content behind a content warning when this is `true`.
          public var sensitive: Bool { __data["sensitive"] }
          /// The audience allowed to view this post and whether it appears in public timelines. The value cannot be changed after the post has been federated.
          public var rawVisibility: GraphQLEnum<HackersPub.PostVisibility> { __data["rawVisibility"] }
          /// The actor who authored or boosted this post.
          public var actor: Actor { __data["actor"] }
          /// Media attachments on this post, in display order. For federated posts the URLs point to the originating instance.  Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator: attachments are part of the hidden content.
          public var media: [Medium] { __data["media"] }

          public struct Fragments: FragmentContainer {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            public var postFields: PostFields { _toFragment() }
            public var postCoreFields: PostCoreFields { _toFragment() }
            public var quotedPostFields: QuotedPostFields { _toFragment() }
          }

          /// Node.AsPost.ReplyTarget
          ///
          /// Parent Type: `Post`
          nonisolated public struct ReplyTarget: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Post }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .fragment(PostFields.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              PostDetailQuery.Data.Node.AsPost.ReplyTarget.self,
              PostFields.self,
              PostCoreFields.self,
              QuotedPostFields.self
            ] }

            /// The post being quoted inline. `null` for posts that are not quotes, when the quoting post is censored or its author is hidden by a moderation sanction and the viewer is neither its author nor a moderator (the quoted target is part of the censored content), and also when the quoted post is not visible to the viewer (e.g., a followers-only post the viewer does not follow), so a public quote cannot leak its private target.
            public var quotedPost: QuotedPost? { __data["quotedPost"] }
            /// The post being boosted. Non-null only for boost wrapper rows. When this is non-null, `content` is empty and `url` mirrors the shared post's URL.  `null` when the boost wrapper itself is censored, or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator (what was boosted is the censored content), and also when the boosted post is not visible to the viewer (e.g., a followers-only post the viewer does not follow), so a boost cannot leak its private target.
            public var sharedPost: SharedPost? { __data["sharedPost"] }
            /// Whether the selected viewer account has boosted this post. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
            public var viewerHasShared: Bool { __data["viewerHasShared"] }
            /// Whether the authenticated viewer has bookmarked this post. Always `false` for unauthenticated requests.
            public var viewerHasBookmarked: Bool { __data["viewerHasBookmarked"] }
            /// Whether the selected viewer account is allowed to boost this post, based on visibility and block state. A censored post cannot be boosted by anyone (including its author or a moderator), so this is `false` for censored posts. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
            public var viewerCanShare: Bool { __data["viewerCanShare"] }
            /// Whether the selected viewer account is allowed to quote this post, based on `quotePolicy`, visibility, and block state. A censored post cannot be quoted by anyone (including its author or a moderator), so this is `false` for censored posts. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
            public var viewerCanQuote: Bool { __data["viewerCanQuote"] }
            /// Whether the selected viewer account is allowed to reply to this post, based on visibility and block state. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
            public var viewerCanReply: Bool { __data["viewerCanReply"] }
            public var engagementStats: EngagementStats { __data["engagementStats"] }
            /// Actors explicitly @-mentioned in this post. Does not include implicit mentions (e.g., the author of the post being replied to). Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator, since the mention targets are part of the censored content.
            public var mentions: Mentions { __data["mentions"] }
            public var reactionGroups: [ReactionGroup] { __data["reactionGroups"] }
            public var id: HackersPub.ID { __data["id"] }
            /// The post's title. Non-null for `Article`s and local poll `Question`s; `null` for `Note`s and boost wrappers.  `null` when the post is censored or its author is hidden by a moderation sanction (or it is a boost wrapper of such a post, whose title it copies) and the viewer is neither the content's author nor a moderator.
            public var name: String? { __data["name"] }
            public var published: HackersPub.DateTime { __data["published"] }
            /// Author-provided or LLM-generated summary of the post. `null` when no summary has been set. For LLM summaries, check `ArticleContent.summary` and `summaryStarted` instead, as those are tracked per language on articles.  `null` when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
            public var summary: String? { __data["summary"] }
            /// The post's full HTML content, with custom emoji shortcodes rendered as `<img>` elements and external links annotated with `target="_blank"`. Boost wrappers copy the boosted post's content; prefer `sharedPost.content`.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
            public var content: HackersPub.HTML { __data["content"] }
            /// Plain-text excerpt of the post. Returns `summary` when its text is nonblank; otherwise falls back to the HTML content stripped of tags. Sensitive posts without a nonblank summary return an empty string so previews do not reveal their body without a content warning. For a truncated HTML preview, use `excerptHtml` instead.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post) and the viewer is neither the content's author nor a moderator.
            public var excerpt: String { __data["excerpt"] }
            /// The canonical, human-readable URL of this post. For source-backed local posts the path encodes the local source identifier: `Note.sourceId` for notes, `Article.publishedYear` + `Article.slug` for articles, and `Question.sourceId` for questions. It does not encode `Post.uuid`. For federated remote posts and local share wrappers (boosts) this is whatever URL the originating instance advertised (copied from the shared post in the boost case) and is unrelated to the wrapper's own row PK. Prefer this field over hand-building a path from `Post.uuid`: `uuid` is the row PK and does not match the path here for source-backed local posts.  `null` when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the content's author nor a moderator, EXCEPT for a local post (whose own permalink renders the notice): a boost wrapper's URL mirrors the boosted post's, and a remote post's URL points at the uncensored copy on its origin instance, so both are hidden.
            public var url: HackersPub.URL? { __data["url"] }
            /// The post's ActivityPub IRI, used as its canonical identifier in federation. For local posts this is an `/ap/…` endpoint; for remote posts it is whatever IRI the originating instance assigned. Prefer `url` for human-readable links.  When the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator, a remote IRI (or a boost wrapper's, whose `url` is also nulled) is replaced with the local permalink that renders the notice, so a `url ?? iri` fallback never leaks the uncensored origin. A local non-wrapper post keeps its own `/ap/…` IRI (it does not point outside this instance).
            public var iri: HackersPub.URL { __data["iri"] }
            /// Whether the post is marked as sensitive (NSFW). Clients should hide the content behind a content warning when this is `true`.
            public var sensitive: Bool { __data["sensitive"] }
            /// The audience allowed to view this post and whether it appears in public timelines. The value cannot be changed after the post has been federated.
            public var rawVisibility: GraphQLEnum<HackersPub.PostVisibility> { __data["rawVisibility"] }
            /// The actor who authored or boosted this post.
            public var actor: Actor { __data["actor"] }
            /// Media attachments on this post, in display order. For federated posts the URLs point to the originating instance.  Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator: attachments are part of the hidden content.
            public var media: [Medium] { __data["media"] }

            public var asQuestion: AsQuestion? { _asInlineFragment() }

            public struct Fragments: FragmentContainer {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              public var postFields: PostFields { _toFragment() }
              public var postCoreFields: PostCoreFields { _toFragment() }
              public var quotedPostFields: QuotedPostFields { _toFragment() }
            }

            public typealias QuotedPost = PostFields.QuotedPost

            public typealias SharedPost = PostFields.SharedPost

            public typealias EngagementStats = PostCoreFields.EngagementStats

            public typealias Mentions = PostCoreFields.Mentions

            public typealias ReactionGroup = PostCoreFields.ReactionGroup

            public typealias Actor = QuotedPostFields.Actor

            public typealias Medium = QuotedPostFields.Medium

            /// Node.AsPost.ReplyTarget.AsQuestion
            ///
            /// Parent Type: `Question`
            nonisolated public struct AsQuestion: HackersPub.InlineFragment, ApolloAPI.CompositeInlineFragment {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              public typealias RootEntityType = PostDetailQuery.Data.Node.AsPost.ReplyTarget
              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Question }
              @_spi(Execution) public static var __mergedSources: [any ApolloAPI.SelectionSet.Type] { [
                PostFields.self,
                PostCoreFields.self,
                PostCoreFields.AsQuestion.self,
                QuotedPostFields.self,
                PostDetailQuery.Data.Node.AsPost.ReplyTarget.self
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                PostDetailQuery.Data.Node.AsPost.ReplyTarget.self,
                PostDetailQuery.Data.Node.AsPost.ReplyTarget.AsQuestion.self,
                PostFields.self,
                PostCoreFields.self,
                PostCoreFields.AsQuestion.self,
                QuotedPostFields.self
              ] }

              /// The post being quoted inline. `null` for posts that are not quotes, when the quoting post is censored or its author is hidden by a moderation sanction and the viewer is neither its author nor a moderator (the quoted target is part of the censored content), and also when the quoted post is not visible to the viewer (e.g., a followers-only post the viewer does not follow), so a public quote cannot leak its private target.
              public var quotedPost: QuotedPost? { __data["quotedPost"] }
              /// The post being boosted. Non-null only for boost wrapper rows. When this is non-null, `content` is empty and `url` mirrors the shared post's URL.  `null` when the boost wrapper itself is censored, or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator (what was boosted is the censored content), and also when the boosted post is not visible to the viewer (e.g., a followers-only post the viewer does not follow), so a boost cannot leak its private target.
              public var sharedPost: SharedPost? { __data["sharedPost"] }
              /// Whether the selected viewer account has boosted this post. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
              public var viewerHasShared: Bool { __data["viewerHasShared"] }
              /// Whether the authenticated viewer has bookmarked this post. Always `false` for unauthenticated requests.
              public var viewerHasBookmarked: Bool { __data["viewerHasBookmarked"] }
              /// Whether the selected viewer account is allowed to boost this post, based on visibility and block state. A censored post cannot be boosted by anyone (including its author or a moderator), so this is `false` for censored posts. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
              public var viewerCanShare: Bool { __data["viewerCanShare"] }
              /// Whether the selected viewer account is allowed to quote this post, based on `quotePolicy`, visibility, and block state. A censored post cannot be quoted by anyone (including its author or a moderator), so this is `false` for censored posts. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
              public var viewerCanQuote: Bool { __data["viewerCanQuote"] }
              /// Whether the selected viewer account is allowed to reply to this post, based on visibility and block state. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
              public var viewerCanReply: Bool { __data["viewerCanReply"] }
              public var engagementStats: EngagementStats { __data["engagementStats"] }
              /// Actors explicitly @-mentioned in this post. Does not include implicit mentions (e.g., the author of the post being replied to). Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator, since the mention targets are part of the censored content.
              public var mentions: Mentions { __data["mentions"] }
              public var reactionGroups: [ReactionGroup] { __data["reactionGroups"] }
              /// Poll data attached to this `Question`, or `null` for shared wrappers and Questions whose remote poll data is unavailable. Authenticated viewers may trigger a remote backfill for missing poll data.  Also `null` when the Question is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator (check `censored` to distinguish the redaction from unavailable poll data).
              public var poll: Poll? { __data["poll"] }
              public var id: HackersPub.ID { __data["id"] }
              /// The post's title. Non-null for `Article`s and local poll `Question`s; `null` for `Note`s and boost wrappers.  `null` when the post is censored or its author is hidden by a moderation sanction (or it is a boost wrapper of such a post, whose title it copies) and the viewer is neither the content's author nor a moderator.
              public var name: String? { __data["name"] }
              public var published: HackersPub.DateTime { __data["published"] }
              /// Author-provided or LLM-generated summary of the post. `null` when no summary has been set. For LLM summaries, check `ArticleContent.summary` and `summaryStarted` instead, as those are tracked per language on articles.  `null` when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
              public var summary: String? { __data["summary"] }
              /// The post's full HTML content, with custom emoji shortcodes rendered as `<img>` elements and external links annotated with `target="_blank"`. Boost wrappers copy the boosted post's content; prefer `sharedPost.content`.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
              public var content: HackersPub.HTML { __data["content"] }
              /// Plain-text excerpt of the post. Returns `summary` when its text is nonblank; otherwise falls back to the HTML content stripped of tags. Sensitive posts without a nonblank summary return an empty string so previews do not reveal their body without a content warning. For a truncated HTML preview, use `excerptHtml` instead.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post) and the viewer is neither the content's author nor a moderator.
              public var excerpt: String { __data["excerpt"] }
              /// The canonical, human-readable URL of this post. For source-backed local posts the path encodes the local source identifier: `Note.sourceId` for notes, `Article.publishedYear` + `Article.slug` for articles, and `Question.sourceId` for questions. It does not encode `Post.uuid`. For federated remote posts and local share wrappers (boosts) this is whatever URL the originating instance advertised (copied from the shared post in the boost case) and is unrelated to the wrapper's own row PK. Prefer this field over hand-building a path from `Post.uuid`: `uuid` is the row PK and does not match the path here for source-backed local posts.  `null` when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the content's author nor a moderator, EXCEPT for a local post (whose own permalink renders the notice): a boost wrapper's URL mirrors the boosted post's, and a remote post's URL points at the uncensored copy on its origin instance, so both are hidden.
              public var url: HackersPub.URL? { __data["url"] }
              /// The post's ActivityPub IRI, used as its canonical identifier in federation. For local posts this is an `/ap/…` endpoint; for remote posts it is whatever IRI the originating instance assigned. Prefer `url` for human-readable links.  When the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator, a remote IRI (or a boost wrapper's, whose `url` is also nulled) is replaced with the local permalink that renders the notice, so a `url ?? iri` fallback never leaks the uncensored origin. A local non-wrapper post keeps its own `/ap/…` IRI (it does not point outside this instance).
              public var iri: HackersPub.URL { __data["iri"] }
              /// Whether the post is marked as sensitive (NSFW). Clients should hide the content behind a content warning when this is `true`.
              public var sensitive: Bool { __data["sensitive"] }
              /// The audience allowed to view this post and whether it appears in public timelines. The value cannot be changed after the post has been federated.
              public var rawVisibility: GraphQLEnum<HackersPub.PostVisibility> { __data["rawVisibility"] }
              /// The actor who authored or boosted this post.
              public var actor: Actor { __data["actor"] }
              /// Media attachments on this post, in display order. For federated posts the URLs point to the originating instance.  Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator: attachments are part of the hidden content.
              public var media: [Medium] { __data["media"] }

              public struct Fragments: FragmentContainer {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public var postCoreFields: PostCoreFields { _toFragment() }
                public var quotedPostFields: QuotedPostFields { _toFragment() }
                public var postFields: PostFields { _toFragment() }
              }

              public typealias QuotedPost = PostFields.QuotedPost

              public typealias SharedPost = PostFields.SharedPost

              public typealias EngagementStats = PostCoreFields.EngagementStats

              public typealias Mentions = PostCoreFields.Mentions

              public typealias ReactionGroup = PostCoreFields.ReactionGroup

              public typealias Poll = PostCoreFields.AsQuestion.Poll

              public typealias Actor = QuotedPostFields.Actor

              public typealias Medium = QuotedPostFields.Medium
            }
          }

          /// Node.AsPost.ReactionDetail
          ///
          /// Parent Type: `ReactionGroup`
          nonisolated public struct ReactionDetail: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.ReactionGroup }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .inlineFragment(AsEmojiReactionGroup.self),
              .inlineFragment(AsCustomEmojiReactionGroup.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              PostDetailQuery.Data.Node.AsPost.ReactionDetail.self
            ] }

            public var asEmojiReactionGroup: AsEmojiReactionGroup? { _asInlineFragment() }
            public var asCustomEmojiReactionGroup: AsCustomEmojiReactionGroup? { _asInlineFragment() }

            /// Node.AsPost.ReactionDetail.AsEmojiReactionGroup
            ///
            /// Parent Type: `EmojiReactionGroup`
            nonisolated public struct AsEmojiReactionGroup: HackersPub.InlineFragment {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              public typealias RootEntityType = PostDetailQuery.Data.Node.AsPost.ReactionDetail
              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.EmojiReactionGroup }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("emoji", String.self),
                .field("reactors", Reactors.self, arguments: ["first": 20]),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                PostDetailQuery.Data.Node.AsPost.ReactionDetail.self,
                PostDetailQuery.Data.Node.AsPost.ReactionDetail.AsEmojiReactionGroup.self
              ] }

              public var emoji: String { __data["emoji"] }
              public var reactors: Reactors { __data["reactors"] }

              /// Node.AsPost.ReactionDetail.AsEmojiReactionGroup.Reactors
              ///
              /// Parent Type: `ReactionGroupReactorsConnection`
              nonisolated public struct Reactors: HackersPub.SelectionSet {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ReactionGroupReactorsConnection }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("__typename", String.self),
                  .field("edges", [Edge].self),
                  .field("pageInfo", PageInfo.self),
                  .field("totalCount", Int.self),
                  .field("viewerHasReacted", Bool.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  PostDetailQuery.Data.Node.AsPost.ReactionDetail.AsEmojiReactionGroup.Reactors.self
                ] }

                public var edges: [Edge] { __data["edges"] }
                public var pageInfo: PageInfo { __data["pageInfo"] }
                public var totalCount: Int { __data["totalCount"] }
                /// Whether the selected viewer account reacted with this reaction group's emoji. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
                public var viewerHasReacted: Bool { __data["viewerHasReacted"] }

                /// Node.AsPost.ReactionDetail.AsEmojiReactionGroup.Reactors.Edge
                ///
                /// Parent Type: `ReactionGroupReactorsConnectionEdge`
                nonisolated public struct Edge: HackersPub.SelectionSet {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ReactionGroupReactorsConnectionEdge }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("__typename", String.self),
                    .field("node", Node.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    PostDetailQuery.Data.Node.AsPost.ReactionDetail.AsEmojiReactionGroup.Reactors.Edge.self
                  ] }

                  public var node: Node { __data["node"] }

                  /// Node.AsPost.ReactionDetail.AsEmojiReactionGroup.Reactors.Edge.Node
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
                      PostDetailQuery.Data.Node.AsPost.ReactionDetail.AsEmojiReactionGroup.Reactors.Edge.Node.self,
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

                /// Node.AsPost.ReactionDetail.AsEmojiReactionGroup.Reactors.PageInfo
                ///
                /// Parent Type: `PageInfo`
                nonisolated public struct PageInfo: HackersPub.SelectionSet {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PageInfo }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("__typename", String.self),
                    .field("hasPreviousPage", Bool.self),
                    .field("hasNextPage", Bool.self),
                    .field("startCursor", String?.self),
                    .field("endCursor", String?.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    PostDetailQuery.Data.Node.AsPost.ReactionDetail.AsEmojiReactionGroup.Reactors.PageInfo.self
                  ] }

                  public var hasPreviousPage: Bool { __data["hasPreviousPage"] }
                  public var hasNextPage: Bool { __data["hasNextPage"] }
                  public var startCursor: String? { __data["startCursor"] }
                  public var endCursor: String? { __data["endCursor"] }
                }
              }
            }

            /// Node.AsPost.ReactionDetail.AsCustomEmojiReactionGroup
            ///
            /// Parent Type: `CustomEmojiReactionGroup`
            nonisolated public struct AsCustomEmojiReactionGroup: HackersPub.InlineFragment {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              public typealias RootEntityType = PostDetailQuery.Data.Node.AsPost.ReactionDetail
              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.CustomEmojiReactionGroup }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("customEmoji", CustomEmoji.self),
                .field("reactors", Reactors.self, arguments: ["first": 20]),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                PostDetailQuery.Data.Node.AsPost.ReactionDetail.self,
                PostDetailQuery.Data.Node.AsPost.ReactionDetail.AsCustomEmojiReactionGroup.self
              ] }

              public var customEmoji: CustomEmoji { __data["customEmoji"] }
              public var reactors: Reactors { __data["reactors"] }

              /// Node.AsPost.ReactionDetail.AsCustomEmojiReactionGroup.CustomEmoji
              ///
              /// Parent Type: `CustomEmoji`
              nonisolated public struct CustomEmoji: HackersPub.SelectionSet {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.CustomEmoji }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("__typename", String.self),
                  .field("id", HackersPub.ID.self),
                  .field("name", String.self),
                  .field("imageUrl", String.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  PostDetailQuery.Data.Node.AsPost.ReactionDetail.AsCustomEmojiReactionGroup.CustomEmoji.self
                ] }

                public var id: HackersPub.ID { __data["id"] }
                public var name: String { __data["name"] }
                public var imageUrl: String { __data["imageUrl"] }
              }

              /// Node.AsPost.ReactionDetail.AsCustomEmojiReactionGroup.Reactors
              ///
              /// Parent Type: `ReactionGroupReactorsConnection`
              nonisolated public struct Reactors: HackersPub.SelectionSet {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ReactionGroupReactorsConnection }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("__typename", String.self),
                  .field("edges", [Edge].self),
                  .field("pageInfo", PageInfo.self),
                  .field("totalCount", Int.self),
                  .field("viewerHasReacted", Bool.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  PostDetailQuery.Data.Node.AsPost.ReactionDetail.AsCustomEmojiReactionGroup.Reactors.self
                ] }

                public var edges: [Edge] { __data["edges"] }
                public var pageInfo: PageInfo { __data["pageInfo"] }
                public var totalCount: Int { __data["totalCount"] }
                /// Whether the selected viewer account reacted with this reaction group's emoji. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
                public var viewerHasReacted: Bool { __data["viewerHasReacted"] }

                /// Node.AsPost.ReactionDetail.AsCustomEmojiReactionGroup.Reactors.Edge
                ///
                /// Parent Type: `ReactionGroupReactorsConnectionEdge`
                nonisolated public struct Edge: HackersPub.SelectionSet {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ReactionGroupReactorsConnectionEdge }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("__typename", String.self),
                    .field("node", Node.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    PostDetailQuery.Data.Node.AsPost.ReactionDetail.AsCustomEmojiReactionGroup.Reactors.Edge.self
                  ] }

                  public var node: Node { __data["node"] }

                  /// Node.AsPost.ReactionDetail.AsCustomEmojiReactionGroup.Reactors.Edge.Node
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
                      PostDetailQuery.Data.Node.AsPost.ReactionDetail.AsCustomEmojiReactionGroup.Reactors.Edge.Node.self,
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

                /// Node.AsPost.ReactionDetail.AsCustomEmojiReactionGroup.Reactors.PageInfo
                ///
                /// Parent Type: `PageInfo`
                nonisolated public struct PageInfo: HackersPub.SelectionSet {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PageInfo }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("__typename", String.self),
                    .field("hasPreviousPage", Bool.self),
                    .field("hasNextPage", Bool.self),
                    .field("startCursor", String?.self),
                    .field("endCursor", String?.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    PostDetailQuery.Data.Node.AsPost.ReactionDetail.AsCustomEmojiReactionGroup.Reactors.PageInfo.self
                  ] }

                  public var hasPreviousPage: Bool { __data["hasPreviousPage"] }
                  public var hasNextPage: Bool { __data["hasNextPage"] }
                  public var startCursor: String? { __data["startCursor"] }
                  public var endCursor: String? { __data["endCursor"] }
                }
              }
            }
          }

          /// Node.AsPost.Replies
          ///
          /// Parent Type: `PostRepliesConnection`
          nonisolated public struct Replies: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PostRepliesConnection }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("edges", [Edge].self),
              .field("pageInfo", PageInfo.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              PostDetailQuery.Data.Node.AsPost.Replies.self
            ] }

            public var edges: [Edge] { __data["edges"] }
            public var pageInfo: PageInfo { __data["pageInfo"] }

            /// Node.AsPost.Replies.Edge
            ///
            /// Parent Type: `PostRepliesConnectionEdge`
            nonisolated public struct Edge: HackersPub.SelectionSet {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PostRepliesConnectionEdge }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("__typename", String.self),
                .field("cursor", String.self),
                .field("node", Node.self),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                PostDetailQuery.Data.Node.AsPost.Replies.Edge.self
              ] }

              public var cursor: String { __data["cursor"] }
              public var node: Node { __data["node"] }

              /// Node.AsPost.Replies.Edge.Node
              ///
              /// Parent Type: `Post`
              nonisolated public struct Node: HackersPub.SelectionSet {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Post }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("__typename", String.self),
                  .fragment(PostFields.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  PostDetailQuery.Data.Node.AsPost.Replies.Edge.Node.self,
                  PostFields.self,
                  PostCoreFields.self,
                  QuotedPostFields.self
                ] }

                /// The post being quoted inline. `null` for posts that are not quotes, when the quoting post is censored or its author is hidden by a moderation sanction and the viewer is neither its author nor a moderator (the quoted target is part of the censored content), and also when the quoted post is not visible to the viewer (e.g., a followers-only post the viewer does not follow), so a public quote cannot leak its private target.
                public var quotedPost: QuotedPost? { __data["quotedPost"] }
                /// The post being boosted. Non-null only for boost wrapper rows. When this is non-null, `content` is empty and `url` mirrors the shared post's URL.  `null` when the boost wrapper itself is censored, or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator (what was boosted is the censored content), and also when the boosted post is not visible to the viewer (e.g., a followers-only post the viewer does not follow), so a boost cannot leak its private target.
                public var sharedPost: SharedPost? { __data["sharedPost"] }
                /// Whether the selected viewer account has boosted this post. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
                public var viewerHasShared: Bool { __data["viewerHasShared"] }
                /// Whether the authenticated viewer has bookmarked this post. Always `false` for unauthenticated requests.
                public var viewerHasBookmarked: Bool { __data["viewerHasBookmarked"] }
                /// Whether the selected viewer account is allowed to boost this post, based on visibility and block state. A censored post cannot be boosted by anyone (including its author or a moderator), so this is `false` for censored posts. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
                public var viewerCanShare: Bool { __data["viewerCanShare"] }
                /// Whether the selected viewer account is allowed to quote this post, based on `quotePolicy`, visibility, and block state. A censored post cannot be quoted by anyone (including its author or a moderator), so this is `false` for censored posts. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
                public var viewerCanQuote: Bool { __data["viewerCanQuote"] }
                /// Whether the selected viewer account is allowed to reply to this post, based on visibility and block state. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
                public var viewerCanReply: Bool { __data["viewerCanReply"] }
                public var engagementStats: EngagementStats { __data["engagementStats"] }
                /// Actors explicitly @-mentioned in this post. Does not include implicit mentions (e.g., the author of the post being replied to). Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator, since the mention targets are part of the censored content.
                public var mentions: Mentions { __data["mentions"] }
                public var reactionGroups: [ReactionGroup] { __data["reactionGroups"] }
                public var id: HackersPub.ID { __data["id"] }
                /// The post's title. Non-null for `Article`s and local poll `Question`s; `null` for `Note`s and boost wrappers.  `null` when the post is censored or its author is hidden by a moderation sanction (or it is a boost wrapper of such a post, whose title it copies) and the viewer is neither the content's author nor a moderator.
                public var name: String? { __data["name"] }
                public var published: HackersPub.DateTime { __data["published"] }
                /// Author-provided or LLM-generated summary of the post. `null` when no summary has been set. For LLM summaries, check `ArticleContent.summary` and `summaryStarted` instead, as those are tracked per language on articles.  `null` when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
                public var summary: String? { __data["summary"] }
                /// The post's full HTML content, with custom emoji shortcodes rendered as `<img>` elements and external links annotated with `target="_blank"`. Boost wrappers copy the boosted post's content; prefer `sharedPost.content`.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
                public var content: HackersPub.HTML { __data["content"] }
                /// Plain-text excerpt of the post. Returns `summary` when its text is nonblank; otherwise falls back to the HTML content stripped of tags. Sensitive posts without a nonblank summary return an empty string so previews do not reveal their body without a content warning. For a truncated HTML preview, use `excerptHtml` instead.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post) and the viewer is neither the content's author nor a moderator.
                public var excerpt: String { __data["excerpt"] }
                /// The canonical, human-readable URL of this post. For source-backed local posts the path encodes the local source identifier: `Note.sourceId` for notes, `Article.publishedYear` + `Article.slug` for articles, and `Question.sourceId` for questions. It does not encode `Post.uuid`. For federated remote posts and local share wrappers (boosts) this is whatever URL the originating instance advertised (copied from the shared post in the boost case) and is unrelated to the wrapper's own row PK. Prefer this field over hand-building a path from `Post.uuid`: `uuid` is the row PK and does not match the path here for source-backed local posts.  `null` when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the content's author nor a moderator, EXCEPT for a local post (whose own permalink renders the notice): a boost wrapper's URL mirrors the boosted post's, and a remote post's URL points at the uncensored copy on its origin instance, so both are hidden.
                public var url: HackersPub.URL? { __data["url"] }
                /// The post's ActivityPub IRI, used as its canonical identifier in federation. For local posts this is an `/ap/…` endpoint; for remote posts it is whatever IRI the originating instance assigned. Prefer `url` for human-readable links.  When the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator, a remote IRI (or a boost wrapper's, whose `url` is also nulled) is replaced with the local permalink that renders the notice, so a `url ?? iri` fallback never leaks the uncensored origin. A local non-wrapper post keeps its own `/ap/…` IRI (it does not point outside this instance).
                public var iri: HackersPub.URL { __data["iri"] }
                /// Whether the post is marked as sensitive (NSFW). Clients should hide the content behind a content warning when this is `true`.
                public var sensitive: Bool { __data["sensitive"] }
                /// The audience allowed to view this post and whether it appears in public timelines. The value cannot be changed after the post has been federated.
                public var rawVisibility: GraphQLEnum<HackersPub.PostVisibility> { __data["rawVisibility"] }
                /// The actor who authored or boosted this post.
                public var actor: Actor { __data["actor"] }
                /// Media attachments on this post, in display order. For federated posts the URLs point to the originating instance.  Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator: attachments are part of the hidden content.
                public var media: [Medium] { __data["media"] }

                public var asQuestion: AsQuestion? { _asInlineFragment() }

                public struct Fragments: FragmentContainer {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  public var postFields: PostFields { _toFragment() }
                  public var postCoreFields: PostCoreFields { _toFragment() }
                  public var quotedPostFields: QuotedPostFields { _toFragment() }
                }

                public typealias QuotedPost = PostFields.QuotedPost

                public typealias SharedPost = PostFields.SharedPost

                public typealias EngagementStats = PostCoreFields.EngagementStats

                public typealias Mentions = PostCoreFields.Mentions

                public typealias ReactionGroup = PostCoreFields.ReactionGroup

                public typealias Actor = QuotedPostFields.Actor

                public typealias Medium = QuotedPostFields.Medium

                /// Node.AsPost.Replies.Edge.Node.AsQuestion
                ///
                /// Parent Type: `Question`
                nonisolated public struct AsQuestion: HackersPub.InlineFragment, ApolloAPI.CompositeInlineFragment {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  public typealias RootEntityType = PostDetailQuery.Data.Node.AsPost.Replies.Edge.Node
                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Question }
                  @_spi(Execution) public static var __mergedSources: [any ApolloAPI.SelectionSet.Type] { [
                    PostFields.self,
                    PostCoreFields.self,
                    PostCoreFields.AsQuestion.self,
                    QuotedPostFields.self,
                    PostDetailQuery.Data.Node.AsPost.Replies.Edge.Node.self
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    PostDetailQuery.Data.Node.AsPost.Replies.Edge.Node.self,
                    PostDetailQuery.Data.Node.AsPost.Replies.Edge.Node.AsQuestion.self,
                    PostFields.self,
                    PostCoreFields.self,
                    PostCoreFields.AsQuestion.self,
                    QuotedPostFields.self
                  ] }

                  /// The post being quoted inline. `null` for posts that are not quotes, when the quoting post is censored or its author is hidden by a moderation sanction and the viewer is neither its author nor a moderator (the quoted target is part of the censored content), and also when the quoted post is not visible to the viewer (e.g., a followers-only post the viewer does not follow), so a public quote cannot leak its private target.
                  public var quotedPost: QuotedPost? { __data["quotedPost"] }
                  /// The post being boosted. Non-null only for boost wrapper rows. When this is non-null, `content` is empty and `url` mirrors the shared post's URL.  `null` when the boost wrapper itself is censored, or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator (what was boosted is the censored content), and also when the boosted post is not visible to the viewer (e.g., a followers-only post the viewer does not follow), so a boost cannot leak its private target.
                  public var sharedPost: SharedPost? { __data["sharedPost"] }
                  /// Whether the selected viewer account has boosted this post. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
                  public var viewerHasShared: Bool { __data["viewerHasShared"] }
                  /// Whether the authenticated viewer has bookmarked this post. Always `false` for unauthenticated requests.
                  public var viewerHasBookmarked: Bool { __data["viewerHasBookmarked"] }
                  /// Whether the selected viewer account is allowed to boost this post, based on visibility and block state. A censored post cannot be boosted by anyone (including its author or a moderator), so this is `false` for censored posts. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
                  public var viewerCanShare: Bool { __data["viewerCanShare"] }
                  /// Whether the selected viewer account is allowed to quote this post, based on `quotePolicy`, visibility, and block state. A censored post cannot be quoted by anyone (including its author or a moderator), so this is `false` for censored posts. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
                  public var viewerCanQuote: Bool { __data["viewerCanQuote"] }
                  /// Whether the selected viewer account is allowed to reply to this post, based on visibility and block state. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
                  public var viewerCanReply: Bool { __data["viewerCanReply"] }
                  public var engagementStats: EngagementStats { __data["engagementStats"] }
                  /// Actors explicitly @-mentioned in this post. Does not include implicit mentions (e.g., the author of the post being replied to). Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator, since the mention targets are part of the censored content.
                  public var mentions: Mentions { __data["mentions"] }
                  public var reactionGroups: [ReactionGroup] { __data["reactionGroups"] }
                  /// Poll data attached to this `Question`, or `null` for shared wrappers and Questions whose remote poll data is unavailable. Authenticated viewers may trigger a remote backfill for missing poll data.  Also `null` when the Question is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator (check `censored` to distinguish the redaction from unavailable poll data).
                  public var poll: Poll? { __data["poll"] }
                  public var id: HackersPub.ID { __data["id"] }
                  /// The post's title. Non-null for `Article`s and local poll `Question`s; `null` for `Note`s and boost wrappers.  `null` when the post is censored or its author is hidden by a moderation sanction (or it is a boost wrapper of such a post, whose title it copies) and the viewer is neither the content's author nor a moderator.
                  public var name: String? { __data["name"] }
                  public var published: HackersPub.DateTime { __data["published"] }
                  /// Author-provided or LLM-generated summary of the post. `null` when no summary has been set. For LLM summaries, check `ArticleContent.summary` and `summaryStarted` instead, as those are tracked per language on articles.  `null` when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
                  public var summary: String? { __data["summary"] }
                  /// The post's full HTML content, with custom emoji shortcodes rendered as `<img>` elements and external links annotated with `target="_blank"`. Boost wrappers copy the boosted post's content; prefer `sharedPost.content`.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
                  public var content: HackersPub.HTML { __data["content"] }
                  /// Plain-text excerpt of the post. Returns `summary` when its text is nonblank; otherwise falls back to the HTML content stripped of tags. Sensitive posts without a nonblank summary return an empty string so previews do not reveal their body without a content warning. For a truncated HTML preview, use `excerptHtml` instead.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post) and the viewer is neither the content's author nor a moderator.
                  public var excerpt: String { __data["excerpt"] }
                  /// The canonical, human-readable URL of this post. For source-backed local posts the path encodes the local source identifier: `Note.sourceId` for notes, `Article.publishedYear` + `Article.slug` for articles, and `Question.sourceId` for questions. It does not encode `Post.uuid`. For federated remote posts and local share wrappers (boosts) this is whatever URL the originating instance advertised (copied from the shared post in the boost case) and is unrelated to the wrapper's own row PK. Prefer this field over hand-building a path from `Post.uuid`: `uuid` is the row PK and does not match the path here for source-backed local posts.  `null` when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the content's author nor a moderator, EXCEPT for a local post (whose own permalink renders the notice): a boost wrapper's URL mirrors the boosted post's, and a remote post's URL points at the uncensored copy on its origin instance, so both are hidden.
                  public var url: HackersPub.URL? { __data["url"] }
                  /// The post's ActivityPub IRI, used as its canonical identifier in federation. For local posts this is an `/ap/…` endpoint; for remote posts it is whatever IRI the originating instance assigned. Prefer `url` for human-readable links.  When the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator, a remote IRI (or a boost wrapper's, whose `url` is also nulled) is replaced with the local permalink that renders the notice, so a `url ?? iri` fallback never leaks the uncensored origin. A local non-wrapper post keeps its own `/ap/…` IRI (it does not point outside this instance).
                  public var iri: HackersPub.URL { __data["iri"] }
                  /// Whether the post is marked as sensitive (NSFW). Clients should hide the content behind a content warning when this is `true`.
                  public var sensitive: Bool { __data["sensitive"] }
                  /// The audience allowed to view this post and whether it appears in public timelines. The value cannot be changed after the post has been federated.
                  public var rawVisibility: GraphQLEnum<HackersPub.PostVisibility> { __data["rawVisibility"] }
                  /// The actor who authored or boosted this post.
                  public var actor: Actor { __data["actor"] }
                  /// Media attachments on this post, in display order. For federated posts the URLs point to the originating instance.  Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator: attachments are part of the hidden content.
                  public var media: [Medium] { __data["media"] }

                  public struct Fragments: FragmentContainer {
                    @_spi(Unsafe) public let __data: DataDict
                    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                    public var postCoreFields: PostCoreFields { _toFragment() }
                    public var quotedPostFields: QuotedPostFields { _toFragment() }
                    public var postFields: PostFields { _toFragment() }
                  }

                  public typealias QuotedPost = PostFields.QuotedPost

                  public typealias SharedPost = PostFields.SharedPost

                  public typealias EngagementStats = PostCoreFields.EngagementStats

                  public typealias Mentions = PostCoreFields.Mentions

                  public typealias ReactionGroup = PostCoreFields.ReactionGroup

                  public typealias Poll = PostCoreFields.AsQuestion.Poll

                  public typealias Actor = QuotedPostFields.Actor

                  public typealias Medium = QuotedPostFields.Medium
                }
              }
            }

            /// Node.AsPost.Replies.PageInfo
            ///
            /// Parent Type: `PageInfo`
            nonisolated public struct PageInfo: HackersPub.SelectionSet {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PageInfo }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("__typename", String.self),
                .field("hasPreviousPage", Bool.self),
                .field("hasNextPage", Bool.self),
                .field("startCursor", String?.self),
                .field("endCursor", String?.self),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                PostDetailQuery.Data.Node.AsPost.Replies.PageInfo.self
              ] }

              public var hasPreviousPage: Bool { __data["hasPreviousPage"] }
              public var hasNextPage: Bool { __data["hasNextPage"] }
              public var startCursor: String? { __data["startCursor"] }
              public var endCursor: String? { __data["endCursor"] }
            }
          }

          public typealias QuotedPost = PostFields.QuotedPost

          public typealias SharedPost = PostFields.SharedPost

          public typealias EngagementStats = PostCoreFields.EngagementStats

          public typealias Mentions = PostCoreFields.Mentions

          public typealias ReactionGroup = PostCoreFields.ReactionGroup

          public typealias Actor = QuotedPostFields.Actor

          public typealias Medium = QuotedPostFields.Medium
        }

        /// Node.AsArticle
        ///
        /// Parent Type: `Article`
        nonisolated public struct AsArticle: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = PostDetailQuery.Data.Node
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Article }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("uuid", HackersPub.UUID.self),
            .field("sourceId", HackersPub.UUID?.self),
            .field("slug", String?.self),
            .field("language", String?.self),
            .field("allowLlmTranslation", Bool?.self),
            .field("tags", [String]?.self),
            .field("contents", [Content].self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PostDetailQuery.Data.Node.self,
            PostDetailQuery.Data.Node.AsArticle.self,
            PostDetailQuery.Data.Node.AsPost.self,
            PostFields.self,
            PostCoreFields.self,
            QuotedPostFields.self
          ] }

          /// The post row's primary key, stable for the lifetime of the post. ⚠️ This is **not** the UUID embedded in `Post.url` for source-backed local posts: local notes that originate here use `Note.sourceId` (= `noteSourceTable.id`), local questions use `Question.sourceId`, and local articles use `Article.publishedYear` + `Article.slug`. The row PK is the right token for posts with no local source row: federated remote posts, local share wrappers (boosts, which carry no source and copy the shared post's URL), and remote `Question`s. `actorByHandle.postByUuid` accepts either the row PK or a source UUID, but resolving by `uuid` for a source-backed local post yields a URL that differs from `Post.url`.
          public var uuid: HackersPub.UUID { __data["uuid"] }
          /// The local source UUID for this article (`articleSourceTable.id`). Non-null only for source-backed local articles (articles originally composed on this instance). Use it when calling APIs that need to resolve the article's attached media, e.g. `renderMarkdown` with an `articleSourceId` argument for edit-time previews. `null` for articles federated in from remote instances.
          public var sourceId: HackersPub.UUID? { __data["sourceId"] }
          /// URL slug for the article, used together with `publishedYear` to build its permalink. `null` for remote articles.
          public var slug: String? { __data["slug"] }
          /// BCP 47 language tag of the post's primary content (e.g., `en`, `ja`). `null` when the language is unknown or not specified by the author.
          public var language: String? { __data["language"] }
          /// Whether the author has enabled LLM-based translation for this article. `null` for articles federated from remote instances.
          public var allowLlmTranslation: Bool? { __data["allowLlmTranslation"] }
          /// Author-assigned tags for this article. `null` for articles federated in from remote instances.  Empty when the post is censored, or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator, since the tags are part of the censored content.
          public var tags: [String]? { __data["tags"] }
          /// All available language versions of this article's content. Pass `language` to get only the best-matching locale (BCP 47 negotiation). Pass `includeBeingTranslated: true` to also include language versions whose LLM translation is still in progress.  Empty when the article is censored or its author is hidden by a moderation sanction, and the viewer is neither its author nor a moderator.
          public var contents: [Content] { __data["contents"] }
          /// The post this post is a reply to. Returns `null` for top-level posts, unresolved parents, and parents hidden from the viewer (e.g., a followers-only post by an actor the viewer does not follow, or a post whose author is hidden by a moderation sanction), so a public reply cannot leak its private parent. A censored parent is still returned and self-redacts its content-bearing fields. Use `reply` to distinguish replies with no visible parent from top-level posts. Pass `actingAccountId` for an organization perspective, matching the perspective of the surrounding query.
          public var replyTarget: ReplyTarget? { __data["replyTarget"] }
          public var reactionDetails: [ReactionDetail] { __data["reactionDetails"] }
          /// Posts that are direct replies to this post, newest first. Censored replies, replies by actors whose content is hidden by a moderation sanction, and replies not visible to the selected viewer account (e.g., followers-only replies by actors the viewer does not follow) are excluded. Pass `actingAccountId` for an organization perspective.
          public var replies: Replies { __data["replies"] }
          /// The post being quoted inline. `null` for posts that are not quotes, when the quoting post is censored or its author is hidden by a moderation sanction and the viewer is neither its author nor a moderator (the quoted target is part of the censored content), and also when the quoted post is not visible to the viewer (e.g., a followers-only post the viewer does not follow), so a public quote cannot leak its private target.
          public var quotedPost: QuotedPost? { __data["quotedPost"] }
          /// The post being boosted. Non-null only for boost wrapper rows. When this is non-null, `content` is empty and `url` mirrors the shared post's URL.  `null` when the boost wrapper itself is censored, or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator (what was boosted is the censored content), and also when the boosted post is not visible to the viewer (e.g., a followers-only post the viewer does not follow), so a boost cannot leak its private target.
          public var sharedPost: SharedPost? { __data["sharedPost"] }
          /// Whether the selected viewer account has boosted this post. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
          public var viewerHasShared: Bool { __data["viewerHasShared"] }
          /// Whether the authenticated viewer has bookmarked this post. Always `false` for unauthenticated requests.
          public var viewerHasBookmarked: Bool { __data["viewerHasBookmarked"] }
          /// Whether the selected viewer account is allowed to boost this post, based on visibility and block state. A censored post cannot be boosted by anyone (including its author or a moderator), so this is `false` for censored posts. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
          public var viewerCanShare: Bool { __data["viewerCanShare"] }
          /// Whether the selected viewer account is allowed to quote this post, based on `quotePolicy`, visibility, and block state. A censored post cannot be quoted by anyone (including its author or a moderator), so this is `false` for censored posts. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
          public var viewerCanQuote: Bool { __data["viewerCanQuote"] }
          /// Whether the selected viewer account is allowed to reply to this post, based on visibility and block state. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
          public var viewerCanReply: Bool { __data["viewerCanReply"] }
          public var engagementStats: EngagementStats { __data["engagementStats"] }
          /// Actors explicitly @-mentioned in this post. Does not include implicit mentions (e.g., the author of the post being replied to). Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator, since the mention targets are part of the censored content.
          public var mentions: Mentions { __data["mentions"] }
          public var reactionGroups: [ReactionGroup] { __data["reactionGroups"] }
          public var id: HackersPub.ID { __data["id"] }
          /// The post's title. Non-null for `Article`s and local poll `Question`s; `null` for `Note`s and boost wrappers.  `null` when the post is censored or its author is hidden by a moderation sanction (or it is a boost wrapper of such a post, whose title it copies) and the viewer is neither the content's author nor a moderator.
          public var name: String? { __data["name"] }
          public var published: HackersPub.DateTime { __data["published"] }
          /// Author-provided or LLM-generated summary of the post. `null` when no summary has been set. For LLM summaries, check `ArticleContent.summary` and `summaryStarted` instead, as those are tracked per language on articles.  `null` when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
          public var summary: String? { __data["summary"] }
          /// The post's full HTML content, with custom emoji shortcodes rendered as `<img>` elements and external links annotated with `target="_blank"`. Boost wrappers copy the boosted post's content; prefer `sharedPost.content`.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
          public var content: HackersPub.HTML { __data["content"] }
          /// Plain-text excerpt of the post. Returns `summary` when its text is nonblank; otherwise falls back to the HTML content stripped of tags. Sensitive posts without a nonblank summary return an empty string so previews do not reveal their body without a content warning. For a truncated HTML preview, use `excerptHtml` instead.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post) and the viewer is neither the content's author nor a moderator.
          public var excerpt: String { __data["excerpt"] }
          /// The canonical, human-readable URL of this post. For source-backed local posts the path encodes the local source identifier: `Note.sourceId` for notes, `Article.publishedYear` + `Article.slug` for articles, and `Question.sourceId` for questions. It does not encode `Post.uuid`. For federated remote posts and local share wrappers (boosts) this is whatever URL the originating instance advertised (copied from the shared post in the boost case) and is unrelated to the wrapper's own row PK. Prefer this field over hand-building a path from `Post.uuid`: `uuid` is the row PK and does not match the path here for source-backed local posts.  `null` when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the content's author nor a moderator, EXCEPT for a local post (whose own permalink renders the notice): a boost wrapper's URL mirrors the boosted post's, and a remote post's URL points at the uncensored copy on its origin instance, so both are hidden.
          public var url: HackersPub.URL? { __data["url"] }
          /// The post's ActivityPub IRI, used as its canonical identifier in federation. For local posts this is an `/ap/…` endpoint; for remote posts it is whatever IRI the originating instance assigned. Prefer `url` for human-readable links.  When the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator, a remote IRI (or a boost wrapper's, whose `url` is also nulled) is replaced with the local permalink that renders the notice, so a `url ?? iri` fallback never leaks the uncensored origin. A local non-wrapper post keeps its own `/ap/…` IRI (it does not point outside this instance).
          public var iri: HackersPub.URL { __data["iri"] }
          /// Whether the post is marked as sensitive (NSFW). Clients should hide the content behind a content warning when this is `true`.
          public var sensitive: Bool { __data["sensitive"] }
          /// The audience allowed to view this post and whether it appears in public timelines. The value cannot be changed after the post has been federated.
          public var rawVisibility: GraphQLEnum<HackersPub.PostVisibility> { __data["rawVisibility"] }
          /// The actor who authored or boosted this post.
          public var actor: Actor { __data["actor"] }
          /// Media attachments on this post, in display order. For federated posts the URLs point to the originating instance.  Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator: attachments are part of the hidden content.
          public var media: [Medium] { __data["media"] }

          public struct Fragments: FragmentContainer {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            public var postFields: PostFields { _toFragment() }
            public var postCoreFields: PostCoreFields { _toFragment() }
            public var quotedPostFields: QuotedPostFields { _toFragment() }
          }

          /// Node.AsArticle.Content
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
              .field("title", String.self),
              .field("content", HackersPub.HTML.self),
              .field("rawContent", HackersPub.Markdown.self),
              .field("summary", String?.self),
              .field("toc", HackersPub.JSON.self),
              .field("beingTranslated", Bool.self),
              .field("originalLanguage", HackersPub.Locale?.self),
              .field("url", HackersPub.URL.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              PostDetailQuery.Data.Node.AsArticle.Content.self
            ] }

            public var id: HackersPub.ID { __data["id"] }
            /// BCP 47 language tag identifying this content version.
            public var language: HackersPub.Locale { __data["language"] }
            /// The article's title in this language.  Empty when the article is censored, or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator.
            public var title: String { __data["title"] }
            /// Rendered HTML of this language version, with media URLs resolved and external links annotated.  Empty when the article is censored, or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator.
            public var content: HackersPub.HTML { __data["content"] }
            /// The raw markdown content for editing.  Empty when the article is censored, or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator.
            public var rawContent: HackersPub.Markdown { __data["rawContent"] }
            /// `null` when the article is censored, or its author is hidden by a moderation sanction, and the viewer is neither its author nor a moderator.  Otherwise the LLM-generated summary for this language version: `null` until generation completes or the result is discarded. A non-`null` `summaryStarted` indicates queued, running, retrying, or failed work.
            public var summary: String? { __data["summary"] }
            /// Table of contents for the article content.  Empty when the article is censored, or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator.
            public var toc: HackersPub.JSON { __data["toc"] }
            /// Whether an LLM translation into this language is currently in progress. When `true`, the content may be incomplete.
            public var beingTranslated: Bool { __data["beingTranslated"] }
            /// The source language this content was translated from. Non-null for every translated version, whether human-written or automatic; `null` for the original content.
            public var originalLanguage: HackersPub.Locale? { __data["originalLanguage"] }
            /// Canonical URL for this language version. For the article's primary language this is `/@username/year/slug`; for other language versions it appends `/{language}` to that path.
            public var url: HackersPub.URL { __data["url"] }
          }

          public typealias ReplyTarget = AsPost.ReplyTarget

          public typealias ReactionDetail = AsPost.ReactionDetail

          public typealias Replies = AsPost.Replies

          public typealias QuotedPost = PostFields.QuotedPost

          public typealias SharedPost = PostFields.SharedPost

          public typealias EngagementStats = PostCoreFields.EngagementStats

          public typealias Mentions = PostCoreFields.Mentions

          public typealias ReactionGroup = PostCoreFields.ReactionGroup

          public typealias Actor = QuotedPostFields.Actor

          public typealias Medium = QuotedPostFields.Medium
        }
      }
    }
  }

}