// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct NotificationsQuery: GraphQLQuery {
    public static let operationName: String = "NotificationsQuery"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"query NotificationsQuery($after: String, $before: String, $first: Int, $last: Int) { viewer { __typename id unreadNotificationsCount notifications(first: $first, after: $after, before: $before, last: $last) { __typename edges { __typename cursor node { __typename id uuid created actors(first: 5) { __typename edges { __typename node { __typename ...ActorFields } } pageInfo { __typename hasNextPage } } ... on FollowNotification { id } ... on MentionNotification { post { __typename ...NotificationPostPreviewFields } } ... on ReplyNotification { post { __typename ...NotificationPostPreviewFields } } ... on QuoteNotification { post { __typename ...NotificationPostPreviewFields } } ... on ReactNotification { emoji customEmoji { __typename id name imageUrl } post { __typename ...NotificationPostPreviewFields } } ... on ShareNotification { post { __typename ...NotificationPostPreviewFields } } ... on PollEndedNotification { post { __typename ...NotificationPostPreviewFields } } ... on SharedPostUpdatedNotification { post { __typename ...NotificationPostPreviewFields } } ... on QuotedPostUpdatedNotification { post { __typename ...NotificationPostPreviewFields } } ... on OrganizationInvitationNotification { id membership { __typename role accepted organization { __typename id name handle actor { __typename ...ActorFields } } } } ... on OrganizationConversionRequestNotification { id request { __typename uuid accepted account { __typename id name handle actor { __typename ...ActorFields } } } } ... on ArticleTranslationSourceChangedNotification { id languages article { __typename id name url } } ... on InvitationGrantedNotification { id amount automatic } } } pageInfo { __typename hasPreviousPage hasNextPage startCursor endCursor } } } }"#,
        fragments: [ActorFields.self, NotificationPostPreviewFields.self, PostMediumFields.self]
      ))

    public var after: GraphQLNullable<String>
    public var before: GraphQLNullable<String>
    public var first: GraphQLNullable<Int32>
    public var last: GraphQLNullable<Int32>

    public init(
      after: GraphQLNullable<String>,
      before: GraphQLNullable<String>,
      first: GraphQLNullable<Int32>,
      last: GraphQLNullable<Int32>
    ) {
      self.after = after
      self.before = before
      self.first = first
      self.last = last
    }

    @_spi(Unsafe) public var __variables: Variables? { [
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
        .field("viewer", Viewer?.self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        NotificationsQuery.Data.self
      ] }

      /// The `Account` of the currently authenticated user, or `null` when not authenticated. Use this as the entry point for all viewer-specific data (notifications, drafts, settings).
      public var viewer: Viewer? { __data["viewer"] }

      /// Viewer
      ///
      /// Parent Type: `Account`
      nonisolated public struct Viewer: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Account }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("id", HackersPub.ID.self),
          .field("unreadNotificationsCount", Int.self),
          .field("notifications", Notifications.self, arguments: [
            "first": .variable("first"),
            "after": .variable("after"),
            "before": .variable("before"),
            "last": .variable("last")
          ]),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          NotificationsQuery.Data.Viewer.self
        ] }

        public var id: HackersPub.ID { __data["id"] }
        /// Number of notifications created after the account's last `markNotificationsAsRead` call. Only visible to the account holder.
        public var unreadNotificationsCount: Int { __data["unreadNotificationsCount"] }
        /// This account's notifications, newest first. Only visible to the account holder, or to accepted members when this is an organization account. Notifications whose actor list is empty are automatically excluded, except system-authored invitation notifications.
        public var notifications: Notifications { __data["notifications"] }

        /// Viewer.Notifications
        ///
        /// Parent Type: `AccountNotificationsConnection`
        nonisolated public struct Notifications: HackersPub.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.AccountNotificationsConnection }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("edges", [Edge].self),
            .field("pageInfo", PageInfo.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            NotificationsQuery.Data.Viewer.Notifications.self
          ] }

          public var edges: [Edge] { __data["edges"] }
          public var pageInfo: PageInfo { __data["pageInfo"] }

          /// Viewer.Notifications.Edge
          ///
          /// Parent Type: `AccountNotificationsConnectionEdge`
          nonisolated public struct Edge: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.AccountNotificationsConnectionEdge }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("cursor", String.self),
              .field("node", Node.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              NotificationsQuery.Data.Viewer.Notifications.Edge.self
            ] }

            public var cursor: String { __data["cursor"] }
            public var node: Node { __data["node"] }

            /// Viewer.Notifications.Edge.Node
            ///
            /// Parent Type: `Notification`
            nonisolated public struct Node: HackersPub.SelectionSet {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Notification }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("__typename", String.self),
                .field("id", HackersPub.ID.self),
                .field("uuid", HackersPub.UUID.self),
                .field("created", HackersPub.DateTime.self),
                .field("actors", Actors.self, arguments: ["first": 5]),
                .inlineFragment(AsFollowNotification.self),
                .inlineFragment(AsMentionNotification.self),
                .inlineFragment(AsReplyNotification.self),
                .inlineFragment(AsQuoteNotification.self),
                .inlineFragment(AsReactNotification.self),
                .inlineFragment(AsShareNotification.self),
                .inlineFragment(AsPollEndedNotification.self),
                .inlineFragment(AsSharedPostUpdatedNotification.self),
                .inlineFragment(AsQuotedPostUpdatedNotification.self),
                .inlineFragment(AsOrganizationInvitationNotification.self),
                .inlineFragment(AsOrganizationConversionRequestNotification.self),
                .inlineFragment(AsArticleTranslationSourceChangedNotification.self),
                .inlineFragment(AsInvitationGrantedNotification.self),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                NotificationsQuery.Data.Viewer.Notifications.Edge.Node.self
              ] }

              public var id: HackersPub.ID { __data["id"] }
              public var uuid: HackersPub.UUID { __data["uuid"] }
              public var created: HackersPub.DateTime { __data["created"] }
              public var actors: Actors { __data["actors"] }

              public var asFollowNotification: AsFollowNotification? { _asInlineFragment() }
              public var asMentionNotification: AsMentionNotification? { _asInlineFragment() }
              public var asReplyNotification: AsReplyNotification? { _asInlineFragment() }
              public var asQuoteNotification: AsQuoteNotification? { _asInlineFragment() }
              public var asReactNotification: AsReactNotification? { _asInlineFragment() }
              public var asShareNotification: AsShareNotification? { _asInlineFragment() }
              public var asPollEndedNotification: AsPollEndedNotification? { _asInlineFragment() }
              public var asSharedPostUpdatedNotification: AsSharedPostUpdatedNotification? { _asInlineFragment() }
              public var asQuotedPostUpdatedNotification: AsQuotedPostUpdatedNotification? { _asInlineFragment() }
              public var asOrganizationInvitationNotification: AsOrganizationInvitationNotification? { _asInlineFragment() }
              public var asOrganizationConversionRequestNotification: AsOrganizationConversionRequestNotification? { _asInlineFragment() }
              public var asArticleTranslationSourceChangedNotification: AsArticleTranslationSourceChangedNotification? { _asInlineFragment() }
              public var asInvitationGrantedNotification: AsInvitationGrantedNotification? { _asInlineFragment() }

              /// Viewer.Notifications.Edge.Node.Actors
              ///
              /// Parent Type: `NotificationActorsConnection`
              nonisolated public struct Actors: HackersPub.SelectionSet {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.NotificationActorsConnection }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("__typename", String.self),
                  .field("edges", [Edge].self),
                  .field("pageInfo", PageInfo.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.Actors.self
                ] }

                public var edges: [Edge] { __data["edges"] }
                public var pageInfo: PageInfo { __data["pageInfo"] }

                /// Viewer.Notifications.Edge.Node.Actors.Edge
                ///
                /// Parent Type: `NotificationActorsConnectionEdge`
                nonisolated public struct Edge: HackersPub.SelectionSet {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.NotificationActorsConnectionEdge }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("__typename", String.self),
                    .field("node", Node.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    NotificationsQuery.Data.Viewer.Notifications.Edge.Node.Actors.Edge.self
                  ] }

                  public var node: Node { __data["node"] }

                  /// Viewer.Notifications.Edge.Node.Actors.Edge.Node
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
                      NotificationsQuery.Data.Viewer.Notifications.Edge.Node.Actors.Edge.Node.self,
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

                /// Viewer.Notifications.Edge.Node.Actors.PageInfo
                ///
                /// Parent Type: `PageInfo`
                nonisolated public struct PageInfo: HackersPub.SelectionSet {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PageInfo }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("__typename", String.self),
                    .field("hasNextPage", Bool.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    NotificationsQuery.Data.Viewer.Notifications.Edge.Node.Actors.PageInfo.self
                  ] }

                  public var hasNextPage: Bool { __data["hasNextPage"] }
                }
              }

              /// Viewer.Notifications.Edge.Node.AsFollowNotification
              ///
              /// Parent Type: `FollowNotification`
              nonisolated public struct AsFollowNotification: HackersPub.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = NotificationsQuery.Data.Viewer.Notifications.Edge.Node
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.FollowNotification }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("id", HackersPub.ID.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.self,
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsFollowNotification.self
                ] }

                public var id: HackersPub.ID { __data["id"] }
                public var uuid: HackersPub.UUID { __data["uuid"] }
                public var created: HackersPub.DateTime { __data["created"] }
                public var actors: Actors { __data["actors"] }
              }

              /// Viewer.Notifications.Edge.Node.AsMentionNotification
              ///
              /// Parent Type: `MentionNotification`
              nonisolated public struct AsMentionNotification: HackersPub.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = NotificationsQuery.Data.Viewer.Notifications.Edge.Node
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.MentionNotification }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("post", Post?.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.self,
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsMentionNotification.self
                ] }

                public var post: Post? { __data["post"] }
                public var id: HackersPub.ID { __data["id"] }
                public var uuid: HackersPub.UUID { __data["uuid"] }
                public var created: HackersPub.DateTime { __data["created"] }
                public var actors: Actors { __data["actors"] }

                /// Viewer.Notifications.Edge.Node.AsMentionNotification.Post
                ///
                /// Parent Type: `Post`
                nonisolated public struct Post: HackersPub.SelectionSet {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Post }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("__typename", String.self),
                    .fragment(NotificationPostPreviewFields.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsMentionNotification.Post.self,
                    NotificationPostPreviewFields.self
                  ] }

                  public var id: HackersPub.ID { __data["id"] }
                  /// The canonical, human-readable URL of this post. For source-backed local posts the path encodes the local source identifier: `Note.sourceId` for notes, `Article.publishedYear` + `Article.slug` for articles, and `Question.sourceId` for questions. It does not encode `Post.uuid`. For federated remote posts and local share wrappers (boosts) this is whatever URL the originating instance advertised (copied from the shared post in the boost case) and is unrelated to the wrapper's own row PK. Prefer this field over hand-building a path from `Post.uuid`: `uuid` is the row PK and does not match the path here for source-backed local posts.  `null` when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the content's author nor a moderator, EXCEPT for a local post (whose own permalink renders the notice): a boost wrapper's URL mirrors the boosted post's, and a remote post's URL points at the uncensored copy on its origin instance, so both are hidden.
                  public var url: HackersPub.URL? { __data["url"] }
                  /// The post's title. Non-null for `Article`s and local poll `Question`s; `null` for `Note`s and boost wrappers.  `null` when the post is censored or its author is hidden by a moderation sanction (or it is a boost wrapper of such a post, whose title it copies) and the viewer is neither the content's author nor a moderator.
                  public var name: String? { __data["name"] }
                  public var published: HackersPub.DateTime { __data["published"] }
                  /// Plain-text excerpt of the post. Returns `summary` when its text is nonblank; otherwise falls back to the HTML content stripped of tags. Sensitive posts without a nonblank summary return an empty string so previews do not reveal their body without a content warning. For a truncated HTML preview, use `excerptHtml` instead.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post) and the viewer is neither the content's author nor a moderator.
                  public var excerpt: String { __data["excerpt"] }
                  /// Author-provided or LLM-generated summary of the post. `null` when no summary has been set. For LLM summaries, check `ArticleContent.summary` and `summaryStarted` instead, as those are tracked per language on articles.  `null` when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
                  public var summary: String? { __data["summary"] }
                  /// Whether the post is marked as sensitive (NSFW). Clients should hide the content behind a content warning when this is `true`.
                  public var sensitive: Bool { __data["sensitive"] }
                  /// The actor who authored or boosted this post.
                  public var actor: Actor { __data["actor"] }
                  /// Media attachments on this post, in display order. For federated posts the URLs point to the originating instance.  Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator: attachments are part of the hidden content.
                  public var media: [Medium] { __data["media"] }

                  public struct Fragments: FragmentContainer {
                    @_spi(Unsafe) public let __data: DataDict
                    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                    public var notificationPostPreviewFields: NotificationPostPreviewFields { _toFragment() }
                  }

                  public typealias Actor = NotificationPostPreviewFields.Actor

                  public typealias Medium = NotificationPostPreviewFields.Medium
                }
              }

              /// Viewer.Notifications.Edge.Node.AsReplyNotification
              ///
              /// Parent Type: `ReplyNotification`
              nonisolated public struct AsReplyNotification: HackersPub.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = NotificationsQuery.Data.Viewer.Notifications.Edge.Node
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ReplyNotification }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("post", Post?.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.self,
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsReplyNotification.self
                ] }

                public var post: Post? { __data["post"] }
                public var id: HackersPub.ID { __data["id"] }
                public var uuid: HackersPub.UUID { __data["uuid"] }
                public var created: HackersPub.DateTime { __data["created"] }
                public var actors: Actors { __data["actors"] }

                /// Viewer.Notifications.Edge.Node.AsReplyNotification.Post
                ///
                /// Parent Type: `Post`
                nonisolated public struct Post: HackersPub.SelectionSet {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Post }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("__typename", String.self),
                    .fragment(NotificationPostPreviewFields.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsReplyNotification.Post.self,
                    NotificationPostPreviewFields.self
                  ] }

                  public var id: HackersPub.ID { __data["id"] }
                  /// The canonical, human-readable URL of this post. For source-backed local posts the path encodes the local source identifier: `Note.sourceId` for notes, `Article.publishedYear` + `Article.slug` for articles, and `Question.sourceId` for questions. It does not encode `Post.uuid`. For federated remote posts and local share wrappers (boosts) this is whatever URL the originating instance advertised (copied from the shared post in the boost case) and is unrelated to the wrapper's own row PK. Prefer this field over hand-building a path from `Post.uuid`: `uuid` is the row PK and does not match the path here for source-backed local posts.  `null` when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the content's author nor a moderator, EXCEPT for a local post (whose own permalink renders the notice): a boost wrapper's URL mirrors the boosted post's, and a remote post's URL points at the uncensored copy on its origin instance, so both are hidden.
                  public var url: HackersPub.URL? { __data["url"] }
                  /// The post's title. Non-null for `Article`s and local poll `Question`s; `null` for `Note`s and boost wrappers.  `null` when the post is censored or its author is hidden by a moderation sanction (or it is a boost wrapper of such a post, whose title it copies) and the viewer is neither the content's author nor a moderator.
                  public var name: String? { __data["name"] }
                  public var published: HackersPub.DateTime { __data["published"] }
                  /// Plain-text excerpt of the post. Returns `summary` when its text is nonblank; otherwise falls back to the HTML content stripped of tags. Sensitive posts without a nonblank summary return an empty string so previews do not reveal their body without a content warning. For a truncated HTML preview, use `excerptHtml` instead.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post) and the viewer is neither the content's author nor a moderator.
                  public var excerpt: String { __data["excerpt"] }
                  /// Author-provided or LLM-generated summary of the post. `null` when no summary has been set. For LLM summaries, check `ArticleContent.summary` and `summaryStarted` instead, as those are tracked per language on articles.  `null` when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
                  public var summary: String? { __data["summary"] }
                  /// Whether the post is marked as sensitive (NSFW). Clients should hide the content behind a content warning when this is `true`.
                  public var sensitive: Bool { __data["sensitive"] }
                  /// The actor who authored or boosted this post.
                  public var actor: Actor { __data["actor"] }
                  /// Media attachments on this post, in display order. For federated posts the URLs point to the originating instance.  Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator: attachments are part of the hidden content.
                  public var media: [Medium] { __data["media"] }

                  public struct Fragments: FragmentContainer {
                    @_spi(Unsafe) public let __data: DataDict
                    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                    public var notificationPostPreviewFields: NotificationPostPreviewFields { _toFragment() }
                  }

                  public typealias Actor = NotificationPostPreviewFields.Actor

                  public typealias Medium = NotificationPostPreviewFields.Medium
                }
              }

              /// Viewer.Notifications.Edge.Node.AsQuoteNotification
              ///
              /// Parent Type: `QuoteNotification`
              nonisolated public struct AsQuoteNotification: HackersPub.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = NotificationsQuery.Data.Viewer.Notifications.Edge.Node
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.QuoteNotification }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("post", Post?.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.self,
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsQuoteNotification.self
                ] }

                public var post: Post? { __data["post"] }
                public var id: HackersPub.ID { __data["id"] }
                public var uuid: HackersPub.UUID { __data["uuid"] }
                public var created: HackersPub.DateTime { __data["created"] }
                public var actors: Actors { __data["actors"] }

                /// Viewer.Notifications.Edge.Node.AsQuoteNotification.Post
                ///
                /// Parent Type: `Post`
                nonisolated public struct Post: HackersPub.SelectionSet {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Post }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("__typename", String.self),
                    .fragment(NotificationPostPreviewFields.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsQuoteNotification.Post.self,
                    NotificationPostPreviewFields.self
                  ] }

                  public var id: HackersPub.ID { __data["id"] }
                  /// The canonical, human-readable URL of this post. For source-backed local posts the path encodes the local source identifier: `Note.sourceId` for notes, `Article.publishedYear` + `Article.slug` for articles, and `Question.sourceId` for questions. It does not encode `Post.uuid`. For federated remote posts and local share wrappers (boosts) this is whatever URL the originating instance advertised (copied from the shared post in the boost case) and is unrelated to the wrapper's own row PK. Prefer this field over hand-building a path from `Post.uuid`: `uuid` is the row PK and does not match the path here for source-backed local posts.  `null` when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the content's author nor a moderator, EXCEPT for a local post (whose own permalink renders the notice): a boost wrapper's URL mirrors the boosted post's, and a remote post's URL points at the uncensored copy on its origin instance, so both are hidden.
                  public var url: HackersPub.URL? { __data["url"] }
                  /// The post's title. Non-null for `Article`s and local poll `Question`s; `null` for `Note`s and boost wrappers.  `null` when the post is censored or its author is hidden by a moderation sanction (or it is a boost wrapper of such a post, whose title it copies) and the viewer is neither the content's author nor a moderator.
                  public var name: String? { __data["name"] }
                  public var published: HackersPub.DateTime { __data["published"] }
                  /// Plain-text excerpt of the post. Returns `summary` when its text is nonblank; otherwise falls back to the HTML content stripped of tags. Sensitive posts without a nonblank summary return an empty string so previews do not reveal their body without a content warning. For a truncated HTML preview, use `excerptHtml` instead.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post) and the viewer is neither the content's author nor a moderator.
                  public var excerpt: String { __data["excerpt"] }
                  /// Author-provided or LLM-generated summary of the post. `null` when no summary has been set. For LLM summaries, check `ArticleContent.summary` and `summaryStarted` instead, as those are tracked per language on articles.  `null` when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
                  public var summary: String? { __data["summary"] }
                  /// Whether the post is marked as sensitive (NSFW). Clients should hide the content behind a content warning when this is `true`.
                  public var sensitive: Bool { __data["sensitive"] }
                  /// The actor who authored or boosted this post.
                  public var actor: Actor { __data["actor"] }
                  /// Media attachments on this post, in display order. For federated posts the URLs point to the originating instance.  Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator: attachments are part of the hidden content.
                  public var media: [Medium] { __data["media"] }

                  public struct Fragments: FragmentContainer {
                    @_spi(Unsafe) public let __data: DataDict
                    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                    public var notificationPostPreviewFields: NotificationPostPreviewFields { _toFragment() }
                  }

                  public typealias Actor = NotificationPostPreviewFields.Actor

                  public typealias Medium = NotificationPostPreviewFields.Medium
                }
              }

              /// Viewer.Notifications.Edge.Node.AsReactNotification
              ///
              /// Parent Type: `ReactNotification`
              nonisolated public struct AsReactNotification: HackersPub.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = NotificationsQuery.Data.Viewer.Notifications.Edge.Node
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ReactNotification }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("emoji", String?.self),
                  .field("customEmoji", CustomEmoji?.self),
                  .field("post", Post?.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.self,
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsReactNotification.self
                ] }

                public var emoji: String? { __data["emoji"] }
                public var customEmoji: CustomEmoji? { __data["customEmoji"] }
                public var post: Post? { __data["post"] }
                public var id: HackersPub.ID { __data["id"] }
                public var uuid: HackersPub.UUID { __data["uuid"] }
                public var created: HackersPub.DateTime { __data["created"] }
                public var actors: Actors { __data["actors"] }

                /// Viewer.Notifications.Edge.Node.AsReactNotification.CustomEmoji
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
                    NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsReactNotification.CustomEmoji.self
                  ] }

                  public var id: HackersPub.ID { __data["id"] }
                  public var name: String { __data["name"] }
                  public var imageUrl: String { __data["imageUrl"] }
                }

                /// Viewer.Notifications.Edge.Node.AsReactNotification.Post
                ///
                /// Parent Type: `Post`
                nonisolated public struct Post: HackersPub.SelectionSet {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Post }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("__typename", String.self),
                    .fragment(NotificationPostPreviewFields.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsReactNotification.Post.self,
                    NotificationPostPreviewFields.self
                  ] }

                  public var id: HackersPub.ID { __data["id"] }
                  /// The canonical, human-readable URL of this post. For source-backed local posts the path encodes the local source identifier: `Note.sourceId` for notes, `Article.publishedYear` + `Article.slug` for articles, and `Question.sourceId` for questions. It does not encode `Post.uuid`. For federated remote posts and local share wrappers (boosts) this is whatever URL the originating instance advertised (copied from the shared post in the boost case) and is unrelated to the wrapper's own row PK. Prefer this field over hand-building a path from `Post.uuid`: `uuid` is the row PK and does not match the path here for source-backed local posts.  `null` when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the content's author nor a moderator, EXCEPT for a local post (whose own permalink renders the notice): a boost wrapper's URL mirrors the boosted post's, and a remote post's URL points at the uncensored copy on its origin instance, so both are hidden.
                  public var url: HackersPub.URL? { __data["url"] }
                  /// The post's title. Non-null for `Article`s and local poll `Question`s; `null` for `Note`s and boost wrappers.  `null` when the post is censored or its author is hidden by a moderation sanction (or it is a boost wrapper of such a post, whose title it copies) and the viewer is neither the content's author nor a moderator.
                  public var name: String? { __data["name"] }
                  public var published: HackersPub.DateTime { __data["published"] }
                  /// Plain-text excerpt of the post. Returns `summary` when its text is nonblank; otherwise falls back to the HTML content stripped of tags. Sensitive posts without a nonblank summary return an empty string so previews do not reveal their body without a content warning. For a truncated HTML preview, use `excerptHtml` instead.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post) and the viewer is neither the content's author nor a moderator.
                  public var excerpt: String { __data["excerpt"] }
                  /// Author-provided or LLM-generated summary of the post. `null` when no summary has been set. For LLM summaries, check `ArticleContent.summary` and `summaryStarted` instead, as those are tracked per language on articles.  `null` when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
                  public var summary: String? { __data["summary"] }
                  /// Whether the post is marked as sensitive (NSFW). Clients should hide the content behind a content warning when this is `true`.
                  public var sensitive: Bool { __data["sensitive"] }
                  /// The actor who authored or boosted this post.
                  public var actor: Actor { __data["actor"] }
                  /// Media attachments on this post, in display order. For federated posts the URLs point to the originating instance.  Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator: attachments are part of the hidden content.
                  public var media: [Medium] { __data["media"] }

                  public struct Fragments: FragmentContainer {
                    @_spi(Unsafe) public let __data: DataDict
                    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                    public var notificationPostPreviewFields: NotificationPostPreviewFields { _toFragment() }
                  }

                  public typealias Actor = NotificationPostPreviewFields.Actor

                  public typealias Medium = NotificationPostPreviewFields.Medium
                }
              }

              /// Viewer.Notifications.Edge.Node.AsShareNotification
              ///
              /// Parent Type: `ShareNotification`
              nonisolated public struct AsShareNotification: HackersPub.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = NotificationsQuery.Data.Viewer.Notifications.Edge.Node
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ShareNotification }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("post", Post?.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.self,
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsShareNotification.self
                ] }

                public var post: Post? { __data["post"] }
                public var id: HackersPub.ID { __data["id"] }
                public var uuid: HackersPub.UUID { __data["uuid"] }
                public var created: HackersPub.DateTime { __data["created"] }
                public var actors: Actors { __data["actors"] }

                /// Viewer.Notifications.Edge.Node.AsShareNotification.Post
                ///
                /// Parent Type: `Post`
                nonisolated public struct Post: HackersPub.SelectionSet {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Post }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("__typename", String.self),
                    .fragment(NotificationPostPreviewFields.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsShareNotification.Post.self,
                    NotificationPostPreviewFields.self
                  ] }

                  public var id: HackersPub.ID { __data["id"] }
                  /// The canonical, human-readable URL of this post. For source-backed local posts the path encodes the local source identifier: `Note.sourceId` for notes, `Article.publishedYear` + `Article.slug` for articles, and `Question.sourceId` for questions. It does not encode `Post.uuid`. For federated remote posts and local share wrappers (boosts) this is whatever URL the originating instance advertised (copied from the shared post in the boost case) and is unrelated to the wrapper's own row PK. Prefer this field over hand-building a path from `Post.uuid`: `uuid` is the row PK and does not match the path here for source-backed local posts.  `null` when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the content's author nor a moderator, EXCEPT for a local post (whose own permalink renders the notice): a boost wrapper's URL mirrors the boosted post's, and a remote post's URL points at the uncensored copy on its origin instance, so both are hidden.
                  public var url: HackersPub.URL? { __data["url"] }
                  /// The post's title. Non-null for `Article`s and local poll `Question`s; `null` for `Note`s and boost wrappers.  `null` when the post is censored or its author is hidden by a moderation sanction (or it is a boost wrapper of such a post, whose title it copies) and the viewer is neither the content's author nor a moderator.
                  public var name: String? { __data["name"] }
                  public var published: HackersPub.DateTime { __data["published"] }
                  /// Plain-text excerpt of the post. Returns `summary` when its text is nonblank; otherwise falls back to the HTML content stripped of tags. Sensitive posts without a nonblank summary return an empty string so previews do not reveal their body without a content warning. For a truncated HTML preview, use `excerptHtml` instead.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post) and the viewer is neither the content's author nor a moderator.
                  public var excerpt: String { __data["excerpt"] }
                  /// Author-provided or LLM-generated summary of the post. `null` when no summary has been set. For LLM summaries, check `ArticleContent.summary` and `summaryStarted` instead, as those are tracked per language on articles.  `null` when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
                  public var summary: String? { __data["summary"] }
                  /// Whether the post is marked as sensitive (NSFW). Clients should hide the content behind a content warning when this is `true`.
                  public var sensitive: Bool { __data["sensitive"] }
                  /// The actor who authored or boosted this post.
                  public var actor: Actor { __data["actor"] }
                  /// Media attachments on this post, in display order. For federated posts the URLs point to the originating instance.  Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator: attachments are part of the hidden content.
                  public var media: [Medium] { __data["media"] }

                  public struct Fragments: FragmentContainer {
                    @_spi(Unsafe) public let __data: DataDict
                    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                    public var notificationPostPreviewFields: NotificationPostPreviewFields { _toFragment() }
                  }

                  public typealias Actor = NotificationPostPreviewFields.Actor

                  public typealias Medium = NotificationPostPreviewFields.Medium
                }
              }

              /// Viewer.Notifications.Edge.Node.AsPollEndedNotification
              ///
              /// Parent Type: `PollEndedNotification`
              nonisolated public struct AsPollEndedNotification: HackersPub.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = NotificationsQuery.Data.Viewer.Notifications.Edge.Node
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PollEndedNotification }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("post", Post?.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.self,
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsPollEndedNotification.self
                ] }

                /// The ended `Question` post. This may be `null` if the post was deleted after the notification was created.
                public var post: Post? { __data["post"] }
                public var id: HackersPub.ID { __data["id"] }
                public var uuid: HackersPub.UUID { __data["uuid"] }
                public var created: HackersPub.DateTime { __data["created"] }
                public var actors: Actors { __data["actors"] }

                /// Viewer.Notifications.Edge.Node.AsPollEndedNotification.Post
                ///
                /// Parent Type: `Post`
                nonisolated public struct Post: HackersPub.SelectionSet {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Post }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("__typename", String.self),
                    .fragment(NotificationPostPreviewFields.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsPollEndedNotification.Post.self,
                    NotificationPostPreviewFields.self
                  ] }

                  public var id: HackersPub.ID { __data["id"] }
                  /// The canonical, human-readable URL of this post. For source-backed local posts the path encodes the local source identifier: `Note.sourceId` for notes, `Article.publishedYear` + `Article.slug` for articles, and `Question.sourceId` for questions. It does not encode `Post.uuid`. For federated remote posts and local share wrappers (boosts) this is whatever URL the originating instance advertised (copied from the shared post in the boost case) and is unrelated to the wrapper's own row PK. Prefer this field over hand-building a path from `Post.uuid`: `uuid` is the row PK and does not match the path here for source-backed local posts.  `null` when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the content's author nor a moderator, EXCEPT for a local post (whose own permalink renders the notice): a boost wrapper's URL mirrors the boosted post's, and a remote post's URL points at the uncensored copy on its origin instance, so both are hidden.
                  public var url: HackersPub.URL? { __data["url"] }
                  /// The post's title. Non-null for `Article`s and local poll `Question`s; `null` for `Note`s and boost wrappers.  `null` when the post is censored or its author is hidden by a moderation sanction (or it is a boost wrapper of such a post, whose title it copies) and the viewer is neither the content's author nor a moderator.
                  public var name: String? { __data["name"] }
                  public var published: HackersPub.DateTime { __data["published"] }
                  /// Plain-text excerpt of the post. Returns `summary` when its text is nonblank; otherwise falls back to the HTML content stripped of tags. Sensitive posts without a nonblank summary return an empty string so previews do not reveal their body without a content warning. For a truncated HTML preview, use `excerptHtml` instead.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post) and the viewer is neither the content's author nor a moderator.
                  public var excerpt: String { __data["excerpt"] }
                  /// Author-provided or LLM-generated summary of the post. `null` when no summary has been set. For LLM summaries, check `ArticleContent.summary` and `summaryStarted` instead, as those are tracked per language on articles.  `null` when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
                  public var summary: String? { __data["summary"] }
                  /// Whether the post is marked as sensitive (NSFW). Clients should hide the content behind a content warning when this is `true`.
                  public var sensitive: Bool { __data["sensitive"] }
                  /// The actor who authored or boosted this post.
                  public var actor: Actor { __data["actor"] }
                  /// Media attachments on this post, in display order. For federated posts the URLs point to the originating instance.  Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator: attachments are part of the hidden content.
                  public var media: [Medium] { __data["media"] }

                  public struct Fragments: FragmentContainer {
                    @_spi(Unsafe) public let __data: DataDict
                    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                    public var notificationPostPreviewFields: NotificationPostPreviewFields { _toFragment() }
                  }

                  public typealias Actor = NotificationPostPreviewFields.Actor

                  public typealias Medium = NotificationPostPreviewFields.Medium
                }
              }

              /// Viewer.Notifications.Edge.Node.AsSharedPostUpdatedNotification
              ///
              /// Parent Type: `SharedPostUpdatedNotification`
              nonisolated public struct AsSharedPostUpdatedNotification: HackersPub.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = NotificationsQuery.Data.Viewer.Notifications.Edge.Node
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.SharedPostUpdatedNotification }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("post", Post?.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.self,
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsSharedPostUpdatedNotification.self
                ] }

                /// The updated post. This may be `null` if the post was deleted after the notification was created.
                public var post: Post? { __data["post"] }
                public var id: HackersPub.ID { __data["id"] }
                public var uuid: HackersPub.UUID { __data["uuid"] }
                public var created: HackersPub.DateTime { __data["created"] }
                public var actors: Actors { __data["actors"] }

                /// Viewer.Notifications.Edge.Node.AsSharedPostUpdatedNotification.Post
                ///
                /// Parent Type: `Post`
                nonisolated public struct Post: HackersPub.SelectionSet {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Post }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("__typename", String.self),
                    .fragment(NotificationPostPreviewFields.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsSharedPostUpdatedNotification.Post.self,
                    NotificationPostPreviewFields.self
                  ] }

                  public var id: HackersPub.ID { __data["id"] }
                  /// The canonical, human-readable URL of this post. For source-backed local posts the path encodes the local source identifier: `Note.sourceId` for notes, `Article.publishedYear` + `Article.slug` for articles, and `Question.sourceId` for questions. It does not encode `Post.uuid`. For federated remote posts and local share wrappers (boosts) this is whatever URL the originating instance advertised (copied from the shared post in the boost case) and is unrelated to the wrapper's own row PK. Prefer this field over hand-building a path from `Post.uuid`: `uuid` is the row PK and does not match the path here for source-backed local posts.  `null` when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the content's author nor a moderator, EXCEPT for a local post (whose own permalink renders the notice): a boost wrapper's URL mirrors the boosted post's, and a remote post's URL points at the uncensored copy on its origin instance, so both are hidden.
                  public var url: HackersPub.URL? { __data["url"] }
                  /// The post's title. Non-null for `Article`s and local poll `Question`s; `null` for `Note`s and boost wrappers.  `null` when the post is censored or its author is hidden by a moderation sanction (or it is a boost wrapper of such a post, whose title it copies) and the viewer is neither the content's author nor a moderator.
                  public var name: String? { __data["name"] }
                  public var published: HackersPub.DateTime { __data["published"] }
                  /// Plain-text excerpt of the post. Returns `summary` when its text is nonblank; otherwise falls back to the HTML content stripped of tags. Sensitive posts without a nonblank summary return an empty string so previews do not reveal their body without a content warning. For a truncated HTML preview, use `excerptHtml` instead.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post) and the viewer is neither the content's author nor a moderator.
                  public var excerpt: String { __data["excerpt"] }
                  /// Author-provided or LLM-generated summary of the post. `null` when no summary has been set. For LLM summaries, check `ArticleContent.summary` and `summaryStarted` instead, as those are tracked per language on articles.  `null` when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
                  public var summary: String? { __data["summary"] }
                  /// Whether the post is marked as sensitive (NSFW). Clients should hide the content behind a content warning when this is `true`.
                  public var sensitive: Bool { __data["sensitive"] }
                  /// The actor who authored or boosted this post.
                  public var actor: Actor { __data["actor"] }
                  /// Media attachments on this post, in display order. For federated posts the URLs point to the originating instance.  Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator: attachments are part of the hidden content.
                  public var media: [Medium] { __data["media"] }

                  public struct Fragments: FragmentContainer {
                    @_spi(Unsafe) public let __data: DataDict
                    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                    public var notificationPostPreviewFields: NotificationPostPreviewFields { _toFragment() }
                  }

                  public typealias Actor = NotificationPostPreviewFields.Actor

                  public typealias Medium = NotificationPostPreviewFields.Medium
                }
              }

              /// Viewer.Notifications.Edge.Node.AsQuotedPostUpdatedNotification
              ///
              /// Parent Type: `QuotedPostUpdatedNotification`
              nonisolated public struct AsQuotedPostUpdatedNotification: HackersPub.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = NotificationsQuery.Data.Viewer.Notifications.Edge.Node
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.QuotedPostUpdatedNotification }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("post", Post?.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.self,
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsQuotedPostUpdatedNotification.self
                ] }

                /// The updated post. This may be `null` if the post was deleted after the notification was created.
                public var post: Post? { __data["post"] }
                public var id: HackersPub.ID { __data["id"] }
                public var uuid: HackersPub.UUID { __data["uuid"] }
                public var created: HackersPub.DateTime { __data["created"] }
                public var actors: Actors { __data["actors"] }

                /// Viewer.Notifications.Edge.Node.AsQuotedPostUpdatedNotification.Post
                ///
                /// Parent Type: `Post`
                nonisolated public struct Post: HackersPub.SelectionSet {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Interfaces.Post }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("__typename", String.self),
                    .fragment(NotificationPostPreviewFields.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsQuotedPostUpdatedNotification.Post.self,
                    NotificationPostPreviewFields.self
                  ] }

                  public var id: HackersPub.ID { __data["id"] }
                  /// The canonical, human-readable URL of this post. For source-backed local posts the path encodes the local source identifier: `Note.sourceId` for notes, `Article.publishedYear` + `Article.slug` for articles, and `Question.sourceId` for questions. It does not encode `Post.uuid`. For federated remote posts and local share wrappers (boosts) this is whatever URL the originating instance advertised (copied from the shared post in the boost case) and is unrelated to the wrapper's own row PK. Prefer this field over hand-building a path from `Post.uuid`: `uuid` is the row PK and does not match the path here for source-backed local posts.  `null` when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the content's author nor a moderator, EXCEPT for a local post (whose own permalink renders the notice): a boost wrapper's URL mirrors the boosted post's, and a remote post's URL points at the uncensored copy on its origin instance, so both are hidden.
                  public var url: HackersPub.URL? { __data["url"] }
                  /// The post's title. Non-null for `Article`s and local poll `Question`s; `null` for `Note`s and boost wrappers.  `null` when the post is censored or its author is hidden by a moderation sanction (or it is a boost wrapper of such a post, whose title it copies) and the viewer is neither the content's author nor a moderator.
                  public var name: String? { __data["name"] }
                  public var published: HackersPub.DateTime { __data["published"] }
                  /// Plain-text excerpt of the post. Returns `summary` when its text is nonblank; otherwise falls back to the HTML content stripped of tags. Sensitive posts without a nonblank summary return an empty string so previews do not reveal their body without a content warning. For a truncated HTML preview, use `excerptHtml` instead.  Empty when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post) and the viewer is neither the content's author nor a moderator.
                  public var excerpt: String { __data["excerpt"] }
                  /// Author-provided or LLM-generated summary of the post. `null` when no summary has been set. For LLM summaries, check `ArticleContent.summary` and `summaryStarted` instead, as those are tracked per language on articles.  `null` when the post is censored or its author is hidden by a moderation sanction (or it boosts such a post), and the viewer is neither the content's author nor a moderator.
                  public var summary: String? { __data["summary"] }
                  /// Whether the post is marked as sensitive (NSFW). Clients should hide the content behind a content warning when this is `true`.
                  public var sensitive: Bool { __data["sensitive"] }
                  /// The actor who authored or boosted this post.
                  public var actor: Actor { __data["actor"] }
                  /// Media attachments on this post, in display order. For federated posts the URLs point to the originating instance.  Empty when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the author nor a moderator: attachments are part of the hidden content.
                  public var media: [Medium] { __data["media"] }

                  public struct Fragments: FragmentContainer {
                    @_spi(Unsafe) public let __data: DataDict
                    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                    public var notificationPostPreviewFields: NotificationPostPreviewFields { _toFragment() }
                  }

                  public typealias Actor = NotificationPostPreviewFields.Actor

                  public typealias Medium = NotificationPostPreviewFields.Medium
                }
              }

              /// Viewer.Notifications.Edge.Node.AsOrganizationInvitationNotification
              ///
              /// Parent Type: `OrganizationInvitationNotification`
              nonisolated public struct AsOrganizationInvitationNotification: HackersPub.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = NotificationsQuery.Data.Viewer.Notifications.Edge.Node
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.OrganizationInvitationNotification }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("id", HackersPub.ID.self),
                  .field("membership", Membership?.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.self,
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsOrganizationInvitationNotification.self
                ] }

                public var id: HackersPub.ID { __data["id"] }
                /// The organization membership invitation represented by this notification. This is `null` if the invitation was removed after the notification was created.
                public var membership: Membership? { __data["membership"] }
                public var uuid: HackersPub.UUID { __data["uuid"] }
                public var created: HackersPub.DateTime { __data["created"] }
                public var actors: Actors { __data["actors"] }

                /// Viewer.Notifications.Edge.Node.AsOrganizationInvitationNotification.Membership
                ///
                /// Parent Type: `OrganizationMembership`
                nonisolated public struct Membership: HackersPub.SelectionSet {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.OrganizationMembership }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("__typename", String.self),
                    .field("role", GraphQLEnum<HackersPub.OrganizationMemberRole>.self),
                    .field("accepted", HackersPub.DateTime?.self),
                    .field("organization", Organization.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsOrganizationInvitationNotification.Membership.self
                  ] }

                  /// Role currently held by the member in this organization.
                  public var role: GraphQLEnum<HackersPub.OrganizationMemberRole> { __data["role"] }
                  /// When the invitation was accepted, or `null` for a pending invite.
                  public var accepted: HackersPub.DateTime? { __data["accepted"] }
                  /// The organization account this membership grants access to.
                  public var organization: Organization { __data["organization"] }

                  /// Viewer.Notifications.Edge.Node.AsOrganizationInvitationNotification.Membership.Organization
                  ///
                  /// Parent Type: `Account`
                  nonisolated public struct Organization: HackersPub.SelectionSet {
                    @_spi(Unsafe) public let __data: DataDict
                    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                    @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Account }
                    @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                      .field("__typename", String.self),
                      .field("id", HackersPub.ID.self),
                      .field("name", String.self),
                      .field("handle", String.self),
                      .field("actor", Actor.self),
                    ] }
                    @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                      NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsOrganizationInvitationNotification.Membership.Organization.self
                    ] }

                    public var id: HackersPub.ID { __data["id"] }
                    /// The account holder's display name.  Empty when the account is permanently suspended (banned) and the viewer is neither the account holder nor a moderator (mirrors the redacted `Actor`).
                    public var name: String { __data["name"] }
                    /// Full fediverse handle including the instance host, e.g., @alice@hackers.pub. Suitable for display and for cross-instance @-mention targeting.
                    public var handle: String { __data["handle"] }
                    /// The public ActivityPub identity for this account. All public data — name, bio, posts, followers — lives on the `Actor`. Use this to access fields that are visible to everyone.
                    public var actor: Actor { __data["actor"] }

                    /// Viewer.Notifications.Edge.Node.AsOrganizationInvitationNotification.Membership.Organization.Actor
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
                        NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsOrganizationInvitationNotification.Membership.Organization.Actor.self,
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
                }
              }

              /// Viewer.Notifications.Edge.Node.AsOrganizationConversionRequestNotification
              ///
              /// Parent Type: `OrganizationConversionRequestNotification`
              nonisolated public struct AsOrganizationConversionRequestNotification: HackersPub.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = NotificationsQuery.Data.Viewer.Notifications.Edge.Node
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.OrganizationConversionRequestNotification }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("id", HackersPub.ID.self),
                  .field("request", Request.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.self,
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsOrganizationConversionRequestNotification.self
                ] }

                public var id: HackersPub.ID { __data["id"] }
                /// The conversion request that can be accepted by this notification's recipient.
                public var request: Request { __data["request"] }
                public var uuid: HackersPub.UUID { __data["uuid"] }
                public var created: HackersPub.DateTime { __data["created"] }
                public var actors: Actors { __data["actors"] }

                /// Viewer.Notifications.Edge.Node.AsOrganizationConversionRequestNotification.Request
                ///
                /// Parent Type: `OrganizationConversionRequest`
                nonisolated public struct Request: HackersPub.SelectionSet {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.OrganizationConversionRequest }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("__typename", String.self),
                    .field("uuid", HackersPub.UUID.self),
                    .field("accepted", HackersPub.DateTime?.self),
                    .field("account", Account.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsOrganizationConversionRequestNotification.Request.self
                  ] }

                  /// Stable UUID for accepting this conversion request.
                  public var uuid: HackersPub.UUID { __data["uuid"] }
                  /// When the request was accepted, or `null` while it is still pending.
                  public var accepted: HackersPub.DateTime? { __data["accepted"] }
                  /// The account that will become an organization after acceptance.
                  public var account: Account { __data["account"] }

                  /// Viewer.Notifications.Edge.Node.AsOrganizationConversionRequestNotification.Request.Account
                  ///
                  /// Parent Type: `Account`
                  nonisolated public struct Account: HackersPub.SelectionSet {
                    @_spi(Unsafe) public let __data: DataDict
                    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                    @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Account }
                    @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                      .field("__typename", String.self),
                      .field("id", HackersPub.ID.self),
                      .field("name", String.self),
                      .field("handle", String.self),
                      .field("actor", Actor.self),
                    ] }
                    @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                      NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsOrganizationConversionRequestNotification.Request.Account.self
                    ] }

                    public var id: HackersPub.ID { __data["id"] }
                    /// The account holder's display name.  Empty when the account is permanently suspended (banned) and the viewer is neither the account holder nor a moderator (mirrors the redacted `Actor`).
                    public var name: String { __data["name"] }
                    /// Full fediverse handle including the instance host, e.g., @alice@hackers.pub. Suitable for display and for cross-instance @-mention targeting.
                    public var handle: String { __data["handle"] }
                    /// The public ActivityPub identity for this account. All public data — name, bio, posts, followers — lives on the `Actor`. Use this to access fields that are visible to everyone.
                    public var actor: Actor { __data["actor"] }

                    /// Viewer.Notifications.Edge.Node.AsOrganizationConversionRequestNotification.Request.Account.Actor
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
                        NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsOrganizationConversionRequestNotification.Request.Account.Actor.self,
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
                }
              }

              /// Viewer.Notifications.Edge.Node.AsArticleTranslationSourceChangedNotification
              ///
              /// Parent Type: `ArticleTranslationSourceChangedNotification`
              nonisolated public struct AsArticleTranslationSourceChangedNotification: HackersPub.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = NotificationsQuery.Data.Viewer.Notifications.Edge.Node
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ArticleTranslationSourceChangedNotification }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("id", HackersPub.ID.self),
                  .field("languages", [HackersPub.Locale].self),
                  .field("article", Article?.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.self,
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsArticleTranslationSourceChangedNotification.self
                ] }

                public var id: HackersPub.ID { __data["id"] }
                /// The languages that need review, sorted. A recipient who has since lost access to the workspace receives an empty list, because the set of languages under way is itself private editing information.
                public var languages: [HackersPub.Locale] { __data["languages"] }
                /// The article whose original changed, or `null` once it has been deleted. Use its `publishedYear` and `slug` to open the translation management screen.
                public var article: Article? { __data["article"] }
                public var uuid: HackersPub.UUID { __data["uuid"] }
                public var created: HackersPub.DateTime { __data["created"] }
                public var actors: Actors { __data["actors"] }

                /// Viewer.Notifications.Edge.Node.AsArticleTranslationSourceChangedNotification.Article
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
                    NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsArticleTranslationSourceChangedNotification.Article.self
                  ] }

                  public var id: HackersPub.ID { __data["id"] }
                  /// The post's title. Non-null for `Article`s and local poll `Question`s; `null` for `Note`s and boost wrappers.  `null` when the post is censored or its author is hidden by a moderation sanction (or it is a boost wrapper of such a post, whose title it copies) and the viewer is neither the content's author nor a moderator.
                  public var name: String? { __data["name"] }
                  /// The canonical, human-readable URL of this post. For source-backed local posts the path encodes the local source identifier: `Note.sourceId` for notes, `Article.publishedYear` + `Article.slug` for articles, and `Question.sourceId` for questions. It does not encode `Post.uuid`. For federated remote posts and local share wrappers (boosts) this is whatever URL the originating instance advertised (copied from the shared post in the boost case) and is unrelated to the wrapper's own row PK. Prefer this field over hand-building a path from `Post.uuid`: `uuid` is the row PK and does not match the path here for source-backed local posts.  `null` when the post is censored or its author is hidden by a moderation sanction, and the viewer is neither the content's author nor a moderator, EXCEPT for a local post (whose own permalink renders the notice): a boost wrapper's URL mirrors the boosted post's, and a remote post's URL points at the uncensored copy on its origin instance, so both are hidden.
                  public var url: HackersPub.URL? { __data["url"] }
                }
              }

              /// Viewer.Notifications.Edge.Node.AsInvitationGrantedNotification
              ///
              /// Parent Type: `InvitationGrantedNotification`
              nonisolated public struct AsInvitationGrantedNotification: HackersPub.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = NotificationsQuery.Data.Viewer.Notifications.Edge.Node
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.InvitationGrantedNotification }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("id", HackersPub.ID.self),
                  .field("amount", Int.self),
                  .field("automatic", Bool.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.self,
                  NotificationsQuery.Data.Viewer.Notifications.Edge.Node.AsInvitationGrantedNotification.self
                ] }

                public var id: HackersPub.ID { __data["id"] }
                /// Number of invitation slots this account received in this distribution.
                public var amount: Int { __data["amount"] }
                /// True when the distribution was automatic or a bulk regeneration, so no moderator actor is named. Direct grants always carry the moderator actor; the model rejects a zero-balance grant whose moderator has no actor row.
                public var automatic: Bool { __data["automatic"] }
                public var uuid: HackersPub.UUID { __data["uuid"] }
                public var created: HackersPub.DateTime { __data["created"] }
                public var actors: Actors { __data["actors"] }
              }
            }
          }

          /// Viewer.Notifications.PageInfo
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
              NotificationsQuery.Data.Viewer.Notifications.PageInfo.self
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