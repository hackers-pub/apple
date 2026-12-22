// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct NewsStoryDetailQuery: GraphQLQuery {
    public static let operationName: String = "NewsStoryDetailQuery"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"query NewsStoryDetailQuery($id: UUID!, $after: String, $first: Int = 20) { newsStory(id: $id) { __typename id uuid url title siteName description discussionCount firstShared latestActivity image { __typename url alt width height } sourceBreakdown { __typename local remote bluesky } sharingPosts(first: $first, after: $after) { __typename edges { __typename cursor node { __typename ...PostFields } } pageInfo { __typename hasNextPage endCursor } } } }"#,
        fragments: [ActorFields.self, PollFields.self, PostCoreFields.self, PostFields.self, PostMediumFields.self, QuotedPostFields.self]
      ))

    public var id: UUID
    public var after: GraphQLNullable<String>
    public var first: GraphQLNullable<Int32>

    public init(
      id: UUID,
      after: GraphQLNullable<String>,
      first: GraphQLNullable<Int32> = 20
    ) {
      self.id = id
      self.after = after
      self.first = first
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "id": id,
      "after": after,
      "first": first
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Query }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("newsStory", NewsStory?.self, arguments: ["id": .variable("id")]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        NewsStoryDetailQuery.Data.self
      ] }

      /// Look up a news story (a shared link) by its row UUID, for the discussion permalink `/news/{uuid}`.  Returns `null` for a malformed id, or for a link that is not a public news story: only links with a qualifying public share (`latestActivity` is not `null`) resolve, so a link seen only in followers-only or direct posts stays private.  A link hidden from the feed by an exclusion pattern (`excludedFromNews`) is still reachable here.
      public var newsStory: NewsStory? { __data["newsStory"] }

      /// NewsStory
      ///
      /// Parent Type: `PostLink`
      nonisolated public struct NewsStory: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PostLink }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("id", HackersPub.ID.self),
          .field("uuid", HackersPub.UUID.self),
          .field("url", HackersPub.URL.self),
          .field("title", String?.self),
          .field("siteName", String?.self),
          .field("description", String?.self),
          .field("discussionCount", Int.self),
          .field("firstShared", HackersPub.DateTime?.self),
          .field("latestActivity", HackersPub.DateTime?.self),
          .field("image", Image?.self),
          .field("sourceBreakdown", SourceBreakdown.self),
          .field("sharingPosts", SharingPosts.self, arguments: [
            "first": .variable("first"),
            "after": .variable("after")
          ]),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          NewsStoryDetailQuery.Data.NewsStory.self
        ] }

        public var id: HackersPub.ID { __data["id"] }
        /// The link's row UUID.  Use this for the stable discussion permalink `/news/{uuid}`; the opaque Relay `id` is for `node(id:)` lookups.
        public var uuid: HackersPub.UUID { __data["uuid"] }
        public var url: HackersPub.URL { __data["url"] }
        public var title: String? { __data["title"] }
        public var siteName: String? { __data["siteName"] }
        public var description: String? { __data["description"] }
        /// Size of this link's federated discussion: its qualifying public direct linked sharing posts (non-bot accounts, or curated preferred sharers) plus their direct public (`public`/`unlisted`) replies and quotes.  Use this as the count of posts to read in the discussion (the `/news/{uuid}` page); unlike `postCount` it includes replies and quotes, but it does not include `Article` boosts that count only toward the score.  Counts direct children only (deeper nesting is not traversed) and is viewer-independent (public posts only).  Censored posts and posts by sanction-hidden actors are excluded, both as shares and as replies/quotes.
        public var discussionCount: Int { __data["discussionCount"] }
        /// When this link was first shared publicly by a qualifying account (a non-bot account, or a curated preferred sharer; censored shares and sanction-hidden actors do not qualify), or `null` if it has never been.  Drives the `NEWEST` order.
        public var firstShared: HackersPub.DateTime? { __data["firstShared"] }
        /// Timestamp of the freshest activity on this link's qualifying shares (the share itself, a reply, a quote, or a reaction); shares are direct linked posts or boosts of `Article` posts backed by this link, public, uncensored, and authored by non-bot, sanction-visible accounts (or curated preferred sharers).  Censored replies/quotes and child posts by sanction-hidden actors do not refresh this timestamp.  A rapid repeat share by the same account does not refresh this (only a first share, a sufficiently-gapped re-share, or genuine replies/quotes/reactions do), so re-posting cannot keep a link pinned at the top.  `null` means the link is not a news story (no qualifying public share); such links are excluded from the feed.
        public var latestActivity: HackersPub.DateTime? { __data["latestActivity"] }
        public var image: Image? { __data["image"] }
        /// Counts of this link's moderation-visible public shares by origin (local / remote / Bluesky bridge), including direct linked posts and boosts of `Article` posts backed by this link.  Excludes shares from bot (`Service`/`Application`) accounts that are not curated preferred sharers.
        public var sourceBreakdown: SourceBreakdown { __data["sourceBreakdown"] }
        /// The posts that share this link, most recently published first, limited to public or unlisted posts that are visible to the viewer.  Shares authored by bot accounts (`Service`/`Application` actors) are excluded unless the account is a curated preferred sharer.  These are the direct linked roots of the link's discussion tree; `Article` boosts can also affect `score`/`postCount` but are not returned here as roots.
        public var sharingPosts: SharingPosts { __data["sharingPosts"] }

        /// NewsStory.Image
        ///
        /// Parent Type: `PostLinkImage`
        nonisolated public struct Image: HackersPub.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PostLinkImage }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("url", HackersPub.URL.self),
            .field("alt", String?.self),
            .field("width", Int?.self),
            .field("height", Int?.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            NewsStoryDetailQuery.Data.NewsStory.Image.self
          ] }

          public var url: HackersPub.URL { __data["url"] }
          public var alt: String? { __data["alt"] }
          public var width: Int? { __data["width"] }
          public var height: Int? { __data["height"] }
        }

        /// NewsStory.SourceBreakdown
        ///
        /// Parent Type: `NewsSourceBreakdown`
        nonisolated public struct SourceBreakdown: HackersPub.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.NewsSourceBreakdown }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("local", Int.self),
            .field("remote", Int.self),
            .field("bluesky", Int.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            NewsStoryDetailQuery.Data.NewsStory.SourceBreakdown.self
          ] }

          /// Public shares authored by local Hackers' Pub accounts.
          public var local: Int { __data["local"] }
          /// Public shares from generic remote fediverse instances (Mastodon, Pleroma, etc.).
          public var remote: Int { __data["remote"] }
          /// Public shares bridged from Bluesky (`@…@bsky.brid.gy`).
          public var bluesky: Int { __data["bluesky"] }
        }

        /// NewsStory.SharingPosts
        ///
        /// Parent Type: `PostLinkSharingPostsConnection`
        nonisolated public struct SharingPosts: HackersPub.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PostLinkSharingPostsConnection }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("edges", [Edge].self),
            .field("pageInfo", PageInfo.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            NewsStoryDetailQuery.Data.NewsStory.SharingPosts.self
          ] }

          public var edges: [Edge] { __data["edges"] }
          public var pageInfo: PageInfo { __data["pageInfo"] }

          /// NewsStory.SharingPosts.Edge
          ///
          /// Parent Type: `PostLinkSharingPostsConnectionEdge`
          nonisolated public struct Edge: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PostLinkSharingPostsConnectionEdge }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("cursor", String.self),
              .field("node", Node.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              NewsStoryDetailQuery.Data.NewsStory.SharingPosts.Edge.self
            ] }

            public var cursor: String { __data["cursor"] }
            public var node: Node { __data["node"] }

            /// NewsStory.SharingPosts.Edge.Node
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
                NewsStoryDetailQuery.Data.NewsStory.SharingPosts.Edge.Node.self,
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

              /// NewsStory.SharingPosts.Edge.Node.AsQuestion
              ///
              /// Parent Type: `Question`
              nonisolated public struct AsQuestion: HackersPub.InlineFragment, ApolloAPI.CompositeInlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = NewsStoryDetailQuery.Data.NewsStory.SharingPosts.Edge.Node
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Question }
                @_spi(Execution) public static var __mergedSources: [any ApolloAPI.SelectionSet.Type] { [
                  NewsStoryDetailQuery.Data.NewsStory.SharingPosts.Edge.Node.self,
                  PostFields.self,
                  PostCoreFields.self,
                  PostCoreFields.AsQuestion.self,
                  QuotedPostFields.self
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  NewsStoryDetailQuery.Data.NewsStory.SharingPosts.Edge.Node.self,
                  NewsStoryDetailQuery.Data.NewsStory.SharingPosts.Edge.Node.AsQuestion.self,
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

                  public var postFields: PostFields { _toFragment() }
                  public var postCoreFields: PostCoreFields { _toFragment() }
                  public var quotedPostFields: QuotedPostFields { _toFragment() }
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

          /// NewsStory.SharingPosts.PageInfo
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
              NewsStoryDetailQuery.Data.NewsStory.SharingPosts.PageInfo.self
            ] }

            public var hasNextPage: Bool { __data["hasNextPage"] }
            public var endCursor: String? { __data["endCursor"] }
          }
        }
      }
    }
  }

}