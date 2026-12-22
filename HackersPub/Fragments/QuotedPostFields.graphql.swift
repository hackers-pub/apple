// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct QuotedPostFields: HackersPub.SelectionSet, Fragment {
    public static var fragmentDefinition: StaticString {
      #"fragment QuotedPostFields on Post { __typename id name published summary content excerpt url iri sensitive rawVisibility: visibility actor { __typename ...ActorFields } media { __typename ...PostMediumFields } }"#
    }

    @_spi(Unsafe) public let __data: DataDict
    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

    @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Post }
    @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
      .field("__typename", String.self),
      .field("id", HackersPub.ID.self),
      .field("name", String?.self),
      .field("published", HackersPub.DateTime.self),
      .field("summary", String?.self),
      .field("content", HackersPub.HTML.self),
      .field("excerpt", String.self),
      .field("url", HackersPub.URL?.self),
      .field("iri", HackersPub.URL.self),
      .field("sensitive", Bool.self),
      .field("visibility", alias: "rawVisibility", GraphQLEnum<HackersPub.PostVisibility>.self),
      .field("actor", Actor.self),
      .field("media", [Medium].self),
    ] }
    @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
      QuotedPostFields.self
    ] }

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

    /// Actor
    ///
    /// Parent Type: `Actor`
    nonisolated public struct Actor: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .fragment(ActorFields.self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        QuotedPostFields.Actor.self,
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

    /// Medium
    ///
    /// Parent Type: `PostMedium`
    nonisolated public struct Medium: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PostMedium }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .fragment(PostMediumFields.self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        QuotedPostFields.Medium.self,
        PostMediumFields.self
      ] }

      public var url: HackersPub.URL { __data["url"] }
      public var thumbnailUrl: String? { __data["thumbnailUrl"] }
      public var alt: String? { __data["alt"] }
      public var height: Int? { __data["height"] }
      public var width: Int? { __data["width"] }
      public var type: HackersPub.MediaType { __data["type"] }
      public var sensitive: Bool { __data["sensitive"] }

      public struct Fragments: FragmentContainer {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        public var postMediumFields: PostMediumFields { _toFragment() }
      }
    }
  }

}