// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct PostCoreFields: HackersPub.SelectionSet, Fragment {
    public static var fragmentDefinition: StaticString {
      #"fragment PostCoreFields on Post { __typename ...QuotedPostFields viewerHasShared viewerHasBookmarked viewerCanShare viewerCanQuote viewerCanReply engagementStats { __typename replies reactions shares quotes } mentions(first: 20) { __typename edges { __typename node { __typename id handle } } } reactionGroups { __typename ... on EmojiReactionGroup { emoji reactors { __typename totalCount viewerHasReacted } } ... on CustomEmojiReactionGroup { customEmoji { __typename id name imageUrl } reactors { __typename totalCount viewerHasReacted } } } ... on Question { poll { __typename ...PollFields } } }"#
    }

    @_spi(Unsafe) public let __data: DataDict
    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

    @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Post }
    @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
      .field("__typename", String.self),
      .field("viewerHasShared", Bool.self),
      .field("viewerHasBookmarked", Bool.self),
      .field("viewerCanShare", Bool.self),
      .field("viewerCanQuote", Bool.self),
      .field("viewerCanReply", Bool.self),
      .field("engagementStats", EngagementStats.self),
      .field("mentions", Mentions.self, arguments: ["first": 20]),
      .field("reactionGroups", [ReactionGroup].self),
      .inlineFragment(AsQuestion.self),
      .fragment(QuotedPostFields.self),
    ] }
    @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
      PostCoreFields.self,
      QuotedPostFields.self
    ] }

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

      public var quotedPostFields: QuotedPostFields { _toFragment() }
    }

    /// EngagementStats
    ///
    /// Parent Type: `PostEngagementStats`
    nonisolated public struct EngagementStats: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PostEngagementStats }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("replies", Int.self),
        .field("reactions", Int.self),
        .field("shares", Int.self),
        .field("quotes", Int.self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        PostCoreFields.EngagementStats.self
      ] }

      public var replies: Int { __data["replies"] }
      public var reactions: Int { __data["reactions"] }
      public var shares: Int { __data["shares"] }
      public var quotes: Int { __data["quotes"] }
    }

    /// Mentions
    ///
    /// Parent Type: `PostMentionsConnection`
    nonisolated public struct Mentions: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PostMentionsConnection }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("edges", [Edge].self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        PostCoreFields.Mentions.self
      ] }

      public var edges: [Edge] { __data["edges"] }

      /// Mentions.Edge
      ///
      /// Parent Type: `PostMentionsConnectionEdge`
      nonisolated public struct Edge: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PostMentionsConnectionEdge }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("node", Node.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          PostCoreFields.Mentions.Edge.self
        ] }

        public var node: Node { __data["node"] }

        /// Mentions.Edge.Node
        ///
        /// Parent Type: `Actor`
        nonisolated public struct Node: HackersPub.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("id", HackersPub.ID.self),
            .field("handle", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PostCoreFields.Mentions.Edge.Node.self
          ] }

          public var id: HackersPub.ID { __data["id"] }
          /// Full fediverse handle in `@username@host` format, ready to use in @-mentions across the fediverse.
          public var handle: String { __data["handle"] }
        }
      }
    }

    /// ReactionGroup
    ///
    /// Parent Type: `ReactionGroup`
    nonisolated public struct ReactionGroup: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.ReactionGroup }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .inlineFragment(AsEmojiReactionGroup.self),
        .inlineFragment(AsCustomEmojiReactionGroup.self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        PostCoreFields.ReactionGroup.self
      ] }

      public var asEmojiReactionGroup: AsEmojiReactionGroup? { _asInlineFragment() }
      public var asCustomEmojiReactionGroup: AsCustomEmojiReactionGroup? { _asInlineFragment() }

      /// ReactionGroup.AsEmojiReactionGroup
      ///
      /// Parent Type: `EmojiReactionGroup`
      nonisolated public struct AsEmojiReactionGroup: HackersPub.InlineFragment {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        public typealias RootEntityType = PostCoreFields.ReactionGroup
        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.EmojiReactionGroup }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("emoji", String.self),
          .field("reactors", Reactors.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          PostCoreFields.ReactionGroup.self,
          PostCoreFields.ReactionGroup.AsEmojiReactionGroup.self
        ] }

        public var emoji: String { __data["emoji"] }
        public var reactors: Reactors { __data["reactors"] }

        /// ReactionGroup.AsEmojiReactionGroup.Reactors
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
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PostCoreFields.ReactionGroup.AsEmojiReactionGroup.Reactors.self
          ] }

          public var totalCount: Int { __data["totalCount"] }
          /// Whether the selected viewer account reacted with this reaction group's emoji. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
          public var viewerHasReacted: Bool { __data["viewerHasReacted"] }
        }
      }

      /// ReactionGroup.AsCustomEmojiReactionGroup
      ///
      /// Parent Type: `CustomEmojiReactionGroup`
      nonisolated public struct AsCustomEmojiReactionGroup: HackersPub.InlineFragment {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        public typealias RootEntityType = PostCoreFields.ReactionGroup
        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.CustomEmojiReactionGroup }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("customEmoji", CustomEmoji.self),
          .field("reactors", Reactors.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          PostCoreFields.ReactionGroup.self,
          PostCoreFields.ReactionGroup.AsCustomEmojiReactionGroup.self
        ] }

        public var customEmoji: CustomEmoji { __data["customEmoji"] }
        public var reactors: Reactors { __data["reactors"] }

        /// ReactionGroup.AsCustomEmojiReactionGroup.CustomEmoji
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
            PostCoreFields.ReactionGroup.AsCustomEmojiReactionGroup.CustomEmoji.self
          ] }

          public var id: HackersPub.ID { __data["id"] }
          public var name: String { __data["name"] }
          public var imageUrl: String { __data["imageUrl"] }
        }

        /// ReactionGroup.AsCustomEmojiReactionGroup.Reactors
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
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PostCoreFields.ReactionGroup.AsCustomEmojiReactionGroup.Reactors.self
          ] }

          public var totalCount: Int { __data["totalCount"] }
          /// Whether the selected viewer account reacted with this reaction group's emoji. Always `false` for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
          public var viewerHasReacted: Bool { __data["viewerHasReacted"] }
        }
      }
    }

    public typealias Actor = QuotedPostFields.Actor

    public typealias Medium = QuotedPostFields.Medium

    /// AsQuestion
    ///
    /// Parent Type: `Question`
    nonisolated public struct AsQuestion: HackersPub.InlineFragment {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      public typealias RootEntityType = PostCoreFields
      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Question }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("poll", Poll?.self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        PostCoreFields.self,
        PostCoreFields.AsQuestion.self,
        QuotedPostFields.self
      ] }

      /// Poll data attached to this `Question`, or `null` for shared wrappers and Questions whose remote poll data is unavailable. Authenticated viewers may trigger a remote backfill for missing poll data.  Also `null` when the Question is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator (check `censored` to distinguish the redaction from unavailable poll data).
      public var poll: Poll? { __data["poll"] }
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

        public var quotedPostFields: QuotedPostFields { _toFragment() }
      }

      /// AsQuestion.Poll
      ///
      /// Parent Type: `Poll`
      nonisolated public struct Poll: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Poll }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .fragment(PollFields.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          PostCoreFields.AsQuestion.Poll.self,
          PollFields.self
        ] }

        public var id: HackersPub.ID { __data["id"] }
        /// When voting closes. Votes submitted after this time are rejected.
        public var ends: HackersPub.DateTime { __data["ends"] }
        /// Whether the voting period has ended (`ends <= now()`).
        public var closed: Bool { __data["closed"] }
        /// Whether voters may select more than one option. When `false`, each voter may choose exactly one option.
        public var multiple: Bool { __data["multiple"] }
        /// Whether the authenticated viewer has cast at least one vote in this poll. Always `false` for unauthenticated requests.
        public var viewerHasVoted: Bool { __data["viewerHasVoted"] }
        /// The poll's voting options, ordered by their display index.
        public var options: [Option] { __data["options"] }
        /// Actors who have voted in this poll (deduplicated across options). Actors whose content is hidden by a moderation sanction (banned local or federation-blocked remote) are excluded from both the edges and `totalCount`.
        public var voters: Voters { __data["voters"] }

        public struct Fragments: FragmentContainer {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public var pollFields: PollFields { _toFragment() }
        }

        public typealias Option = PollFields.Option

        public typealias Voters = PollFields.Voters
      }

      public typealias EngagementStats = PostCoreFields.EngagementStats

      public typealias Mentions = PostCoreFields.Mentions

      public typealias ReactionGroup = PostCoreFields.ReactionGroup

      public typealias Actor = QuotedPostFields.Actor

      public typealias Medium = QuotedPostFields.Medium
    }
  }

}