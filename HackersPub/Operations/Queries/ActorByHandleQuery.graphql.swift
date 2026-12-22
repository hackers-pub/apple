// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct ActorByHandleQuery: GraphQLQuery {
    public static let operationName: String = "ActorByHandleQuery"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"query ActorByHandleQuery($handle: String!, $after: String, $before: String, $first: Int, $last: Int) { actorByHandle(handle: $handle, allowLocalHandle: true) { __typename id handle isViewer name rawName bio avatarUrl ...RelationshipFields url fields { __typename name value } account { __typename id links { __typename id name url handle icon verified } } followers { __typename totalCount } followees { __typename totalCount } posts(first: $first, after: $after, before: $before, last: $last) { __typename edges { __typename cursor node { __typename ...PostFields } } pageInfo { __typename hasPreviousPage hasNextPage startCursor endCursor } } } }"#,
        fragments: [ActorFields.self, PollFields.self, PostCoreFields.self, PostFields.self, PostMediumFields.self, QuotedPostFields.self, RelationshipFields.self]
      ))

    public var handle: String
    public var after: GraphQLNullable<String>
    public var before: GraphQLNullable<String>
    public var first: GraphQLNullable<Int32>
    public var last: GraphQLNullable<Int32>

    public init(
      handle: String,
      after: GraphQLNullable<String>,
      before: GraphQLNullable<String>,
      first: GraphQLNullable<Int32>,
      last: GraphQLNullable<Int32>
    ) {
      self.handle = handle
      self.after = after
      self.before = before
      self.first = first
      self.last = last
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "handle": handle,
      "after": after,
      "before": before,
      "first": first,
      "last": last
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Query }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("actorByHandle", ActorByHandle?.self, arguments: [
          "handle": .variable("handle"),
          "allowLocalHandle": true
        ]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        ActorByHandleQuery.Data.self
      ] }

      /// Look up an actor by their fediverse handle (e.g., `@alice@mastodon.social` or `alice@hackers.pub`). For `user@host` handles not already in the local cache, triggers an outbound WebFinger + ActivityPub fetch and persists the result; this only happens for authenticated requests, since unauthenticated callers are not allowed to spawn outbound federation lookups.
      public var actorByHandle: ActorByHandle? { __data["actorByHandle"] }

      /// ActorByHandle
      ///
      /// Parent Type: `Actor`
      nonisolated public struct ActorByHandle: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("id", HackersPub.ID.self),
          .field("handle", String.self),
          .field("isViewer", Bool.self),
          .field("name", HackersPub.HTML?.self),
          .field("rawName", String?.self),
          .field("bio", HackersPub.HTML?.self),
          .field("avatarUrl", HackersPub.URL.self),
          .field("url", HackersPub.URL?.self),
          .field("fields", [Field].self),
          .field("account", Account?.self),
          .field("followers", Followers.self),
          .field("followees", Followees.self),
          .field("posts", Posts.self, arguments: [
            "first": .variable("first"),
            "after": .variable("after"),
            "before": .variable("before"),
            "last": .variable("last")
          ]),
          .fragment(RelationshipFields.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          ActorByHandleQuery.Data.ActorByHandle.self,
          RelationshipFields.self
        ] }

        public var id: HackersPub.ID { __data["id"] }
        /// Full fediverse handle in `@username@host` format, ready to use in @-mentions across the fediverse.
        public var handle: String { __data["handle"] }
        /// True if this actor belongs to the selected viewer account. Always false for unauthenticated requests. Pass `actingAccountId` to compare against an organization account managed by the authenticated viewer.
        public var isViewer: Bool { __data["isViewer"] }
        /// The actor's display name rendered as HTML, with custom emoji shortcodes replaced by inline `<img>` elements. `null` when the actor has no display name set, or is permanently suspended (banned) and the viewer is neither the actor nor a moderator.
        public var name: HackersPub.HTML? { __data["name"] }
        /// The actor's display name as a plain string, before custom emoji shortcodes are replaced with `<img>` tags. Use `name` instead when rendering to HTML.  `null` when the actor has no display name, or is permanently suspended (banned) and the viewer is neither the actor nor a moderator.
        public var rawName: String? { __data["rawName"] }
        /// The actor's biography rendered as HTML, with custom emoji shortcodes replaced by inline `<img>` elements. `null` when the actor has no bio, or is permanently suspended (banned) and the viewer is neither the actor nor a moderator.
        public var bio: HackersPub.HTML? { __data["bio"] }
        /// URL of the actor's avatar image. Falls back to a Gravatar URL derived from the account's email for local actors without an uploaded avatar.  Replaced with the anonymous placeholder avatar when the actor is permanently suspended (banned) and the viewer is neither the actor nor a moderator.
        public var avatarUrl: HackersPub.URL { __data["avatarUrl"] }
        /// The actor's human-readable profile URL. For local actors this is the web profile page, which differs from `iri` (the ActivityPub endpoint). `null` when the remote instance did not advertise one.
        public var url: HackersPub.URL? { __data["url"] }
        /// Key-value metadata fields from the actor's ActivityPub profile (the `attachment` property). Commonly used for website links, pronouns, or other structured profile information. Values are rendered as HTML.  Empty when the actor is permanently suspended (banned) and the viewer is neither the actor nor a moderator.
        public var fields: [Field] { __data["fields"] }
        /// The local `Account` for this actor, or `null` for remote actors. Non-null only when `local` is `true`.
        public var account: Account? { __data["account"] }
        /// This actor's followers (accepted follows only). Ordered so that the followers the authenticated viewer also follows ("followers you know") come first, then the rest most recently followed first; for an unauthenticated viewer there are no mutual followers, so it is simply most recent first. `totalCount` counts every accepted follower regardless of viewer.
        public var followers: Followers { __data["followers"] }
        public var followees: Followees { __data["followees"] }
        /// All of this actor's posts (Notes, Articles, Questions, and boost wrappers), newest published first. Filtered to posts visible to the selected viewer account. Pass `actingAccountId` for an organization perspective.
        public var posts: Posts { __data["posts"] }
        /// Follow state from the selected viewer account to this actor. Pending remote follows return `PENDING` until an `Accept` or `Reject` arrives. Unauthenticated requests and the selected viewer actor themselves return `NONE`. Pass `actingAccountId` for an organization perspective.
        public var viewerFollowState: GraphQLEnum<HackersPub.ViewerFollowState> { __data["viewerFollowState"] }
        /// True if the selected viewer account has an accepted follow for this actor. Pending follow requests return `false`; use `viewerFollowState` to distinguish `PENDING` from `NONE`. Always false for unauthenticated requests or when the actor is the selected viewer actor themselves. Pass `actingAccountId` for an organization perspective.
        public var viewerFollows: Bool { __data["viewerFollows"] }
        /// True if this actor follows the selected viewer account. Always false for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
        public var followsViewer: Bool { __data["followsViewer"] }
        /// True if the selected viewer account has blocked this actor. Always false for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
        public var viewerBlocks: Bool { __data["viewerBlocks"] }

        public struct Fragments: FragmentContainer {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public var relationshipFields: RelationshipFields { _toFragment() }
        }

        /// ActorByHandle.Field
        ///
        /// Parent Type: `ActorField`
        nonisolated public struct Field: HackersPub.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ActorField }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("name", String.self),
            .field("value", HackersPub.HTML.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            ActorByHandleQuery.Data.ActorByHandle.Field.self
          ] }

          public var name: String { __data["name"] }
          public var value: HackersPub.HTML { __data["value"] }
        }

        /// ActorByHandle.Account
        ///
        /// Parent Type: `Account`
        nonisolated public struct Account: HackersPub.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Account }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("id", HackersPub.ID.self),
            .field("links", [Link].self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            ActorByHandleQuery.Data.ActorByHandle.Account.self
          ] }

          public var id: HackersPub.ID { __data["id"] }
          /// Profile links displayed on the account's public page, ordered by their display index. Links with a non-null `verified` timestamp have passed rel-me verification.  Empty when the account is permanently suspended (banned) and the viewer is neither the account holder nor a moderator, mirroring the suspended ActivityPub actor stub.
          public var links: [Link] { __data["links"] }

          /// ActorByHandle.Account.Link
          ///
          /// Parent Type: `AccountLink`
          nonisolated public struct Link: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.AccountLink }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("id", HackersPub.ID.self),
              .field("name", String.self),
              .field("url", HackersPub.URL.self),
              .field("handle", String?.self),
              .field("icon", GraphQLEnum<HackersPub.AccountLinkIcon>.self),
              .field("verified", HackersPub.DateTime?.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              ActorByHandleQuery.Data.ActorByHandle.Account.Link.self
            ] }

            public var id: HackersPub.ID { __data["id"] }
            public var name: String { __data["name"] }
            public var url: HackersPub.URL { __data["url"] }
            public var handle: String? { __data["handle"] }
            public var icon: GraphQLEnum<HackersPub.AccountLinkIcon> { __data["icon"] }
            public var verified: HackersPub.DateTime? { __data["verified"] }
          }
        }

        /// ActorByHandle.Followers
        ///
        /// Parent Type: `ActorFollowersConnection`
        nonisolated public struct Followers: HackersPub.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ActorFollowersConnection }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("totalCount", Int.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            ActorByHandleQuery.Data.ActorByHandle.Followers.self
          ] }

          public var totalCount: Int { __data["totalCount"] }
        }

        /// ActorByHandle.Followees
        ///
        /// Parent Type: `ActorFolloweesConnection`
        nonisolated public struct Followees: HackersPub.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ActorFolloweesConnection }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("totalCount", Int.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            ActorByHandleQuery.Data.ActorByHandle.Followees.self
          ] }

          public var totalCount: Int { __data["totalCount"] }
        }

        /// ActorByHandle.Posts
        ///
        /// Parent Type: `ActorPostsConnection`
        nonisolated public struct Posts: HackersPub.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ActorPostsConnection }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("edges", [Edge].self),
            .field("pageInfo", PageInfo.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            ActorByHandleQuery.Data.ActorByHandle.Posts.self
          ] }

          public var edges: [Edge] { __data["edges"] }
          public var pageInfo: PageInfo { __data["pageInfo"] }

          /// ActorByHandle.Posts.Edge
          ///
          /// Parent Type: `ActorPostsConnectionEdge`
          nonisolated public struct Edge: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ActorPostsConnectionEdge }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("cursor", String.self),
              .field("node", Node.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              ActorByHandleQuery.Data.ActorByHandle.Posts.Edge.self
            ] }

            public var cursor: String { __data["cursor"] }
            public var node: Node { __data["node"] }

            /// ActorByHandle.Posts.Edge.Node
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
                ActorByHandleQuery.Data.ActorByHandle.Posts.Edge.Node.self,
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

              /// ActorByHandle.Posts.Edge.Node.AsQuestion
              ///
              /// Parent Type: `Question`
              nonisolated public struct AsQuestion: HackersPub.InlineFragment, ApolloAPI.CompositeInlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = ActorByHandleQuery.Data.ActorByHandle.Posts.Edge.Node
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Question }
                @_spi(Execution) public static var __mergedSources: [any ApolloAPI.SelectionSet.Type] { [
                  ActorByHandleQuery.Data.ActorByHandle.Posts.Edge.Node.self,
                  PostFields.self,
                  PostCoreFields.self,
                  PostCoreFields.AsQuestion.self,
                  QuotedPostFields.self
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  ActorByHandleQuery.Data.ActorByHandle.Posts.Edge.Node.self,
                  ActorByHandleQuery.Data.ActorByHandle.Posts.Edge.Node.AsQuestion.self,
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

          /// ActorByHandle.Posts.PageInfo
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
              ActorByHandleQuery.Data.ActorByHandle.Posts.PageInfo.self
            ] }

            public var hasPreviousPage: Bool { __data["hasPreviousPage"] }
            public var hasNextPage: Bool { __data["hasNextPage"] }
            public var startCursor: String? { __data["startCursor"] }
            public var endCursor: String? { __data["endCursor"] }
          }
        }
      }
    }
  }

}