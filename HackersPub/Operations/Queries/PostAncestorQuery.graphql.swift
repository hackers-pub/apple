// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct PostAncestorQuery: GraphQLQuery {
    public static let operationName: String = "PostAncestorQuery"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"query PostAncestorQuery($id: ID!, $first: Int, $after: String) { node(id: $id) { __typename ... on Post { id ancestors(first: $first, after: $after) { __typename edges { __typename cursor node { __typename ...PostFields } } pageInfo { __typename hasNextPage endCursor } } } } }"#,
        fragments: [ActorFields.self, PollFields.self, PostCoreFields.self, PostFields.self, PostMediumFields.self, QuotedPostFields.self]
      ))

    public var id: ID
    public var first: GraphQLNullable<Int32>
    public var after: GraphQLNullable<String>

    public init(
      id: ID,
      first: GraphQLNullable<Int32>,
      after: GraphQLNullable<String>
    ) {
      self.id = id
      self.first = first
      self.after = after
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "id": id,
      "first": first,
      "after": after
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Query }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("node", Node?.self, arguments: ["id": .variable("id")]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        PostAncestorQuery.Data.self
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
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          PostAncestorQuery.Data.Node.self
        ] }

        public var asPost: AsPost? { _asInlineFragment() }

        /// Node.AsPost
        ///
        /// Parent Type: `Post`
        nonisolated public struct AsPost: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = PostAncestorQuery.Data.Node
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Post }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("id", HackersPub.ID.self),
            .field("ancestors", Ancestors.self, arguments: [
              "first": .variable("first"),
              "after": .variable("after")
            ]),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PostAncestorQuery.Data.Node.self,
            PostAncestorQuery.Data.Node.AsPost.self
          ] }

          public var id: HackersPub.ID { __data["id"] }
          /// The chain of posts this post replies to, from the nearest parent toward the thread root: the first node is the same post as `replyTarget`, the last is the oldest reachable ancestor. Ancestors that are censored, whose author is hidden by a moderation sanction, or that are not visible to the viewer are omitted from the chain. To detect such gaps, compare a node's `replyTarget` with the next node: a mismatching id (censored parent) or a `null` `replyTarget` on a node that is not the last one (invisible parent) marks a gap, and a last node with a non-`null` `replyTarget` means the chain continues past what was returned. The walk is bounded to 200 hops server-side. Pass `actingAccountId` for an organization perspective.
          public var ancestors: Ancestors { __data["ancestors"] }

          /// Node.AsPost.Ancestors
          ///
          /// Parent Type: `PostAncestorsConnection`
          nonisolated public struct Ancestors: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PostAncestorsConnection }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("edges", [Edge].self),
              .field("pageInfo", PageInfo.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              PostAncestorQuery.Data.Node.AsPost.Ancestors.self
            ] }

            public var edges: [Edge] { __data["edges"] }
            public var pageInfo: PageInfo { __data["pageInfo"] }

            /// Node.AsPost.Ancestors.Edge
            ///
            /// Parent Type: `PostAncestorsConnectionEdge`
            nonisolated public struct Edge: HackersPub.SelectionSet {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PostAncestorsConnectionEdge }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("__typename", String.self),
                .field("cursor", String.self),
                .field("node", Node.self),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                PostAncestorQuery.Data.Node.AsPost.Ancestors.Edge.self
              ] }

              public var cursor: String { __data["cursor"] }
              public var node: Node { __data["node"] }

              /// Node.AsPost.Ancestors.Edge.Node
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
                  PostAncestorQuery.Data.Node.AsPost.Ancestors.Edge.Node.self,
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

                /// Node.AsPost.Ancestors.Edge.Node.AsQuestion
                ///
                /// Parent Type: `Question`
                nonisolated public struct AsQuestion: HackersPub.InlineFragment, ApolloAPI.CompositeInlineFragment {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  public typealias RootEntityType = PostAncestorQuery.Data.Node.AsPost.Ancestors.Edge.Node
                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Question }
                  @_spi(Execution) public static var __mergedSources: [any ApolloAPI.SelectionSet.Type] { [
                    PostFields.self,
                    PostCoreFields.self,
                    PostCoreFields.AsQuestion.self,
                    QuotedPostFields.self,
                    PostAncestorQuery.Data.Node.AsPost.Ancestors.Edge.Node.self
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    PostAncestorQuery.Data.Node.AsPost.Ancestors.Edge.Node.self,
                    PostAncestorQuery.Data.Node.AsPost.Ancestors.Edge.Node.AsQuestion.self,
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

            /// Node.AsPost.Ancestors.PageInfo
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
                PostAncestorQuery.Data.Node.AsPost.Ancestors.PageInfo.self
              ] }

              public var hasNextPage: Bool { __data["hasNextPage"] }
              public var endCursor: String? { __data["endCursor"] }
            }
          }
        }
      }
    }
  }

}