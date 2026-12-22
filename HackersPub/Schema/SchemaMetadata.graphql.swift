// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

nonisolated public protocol HackersPub_SelectionSet: ApolloAPI.SelectionSet & ApolloAPI.RootSelectionSet & Swift.CustomDebugStringConvertible
where Schema == HackersPub.SchemaMetadata {}

nonisolated public protocol HackersPub_InlineFragment: ApolloAPI.SelectionSet & ApolloAPI.InlineFragment & Swift.CustomDebugStringConvertible
where Schema == HackersPub.SchemaMetadata {}

nonisolated public protocol HackersPub_MutableSelectionSet: ApolloAPI.MutableRootSelectionSet & Swift.CustomDebugStringConvertible
where Schema == HackersPub.SchemaMetadata {}

nonisolated public protocol HackersPub_MutableInlineFragment: ApolloAPI.MutableSelectionSet & ApolloAPI.InlineFragment & Swift.CustomDebugStringConvertible
where Schema == HackersPub.SchemaMetadata {}

public extension HackersPub {
  typealias SelectionSet = HackersPub_SelectionSet

  typealias InlineFragment = HackersPub_InlineFragment

  typealias MutableSelectionSet = HackersPub_MutableSelectionSet

  typealias MutableInlineFragment = HackersPub_MutableInlineFragment

  nonisolated enum SchemaMetadata: ApolloAPI.SchemaMetadata {
    public static let configuration: any ApolloAPI.SchemaConfiguration.Type = SchemaConfiguration.self

    private static let objectTypeMap: [String: ApolloAPI.Object] = [
      "AcceptOrganizationInvitationPayload": HackersPub.Objects.AcceptOrganizationInvitationPayload,
      "Account": HackersPub.Objects.Account,
      "AccountArticleDraftsConnection": HackersPub.Objects.AccountArticleDraftsConnection,
      "AccountArticleDraftsConnectionEdge": HackersPub.Objects.AccountArticleDraftsConnectionEdge,
      "AccountBannedError": HackersPub.Objects.AccountBannedError,
      "AccountDeletionUnavailableError": HackersPub.Objects.AccountDeletionUnavailableError,
      "AccountEmail": HackersPub.Objects.AccountEmail,
      "AccountLink": HackersPub.Objects.AccountLink,
      "AccountNotFoundError": HackersPub.Objects.AccountNotFoundError,
      "AccountNotificationsConnection": HackersPub.Objects.AccountNotificationsConnection,
      "AccountNotificationsConnectionEdge": HackersPub.Objects.AccountNotificationsConnectionEdge,
      "AccountPasskeysConnection": HackersPub.Objects.AccountPasskeysConnection,
      "AccountPasskeysConnectionEdge": HackersPub.Objects.AccountPasskeysConnectionEdge,
      "Actor": HackersPub.Objects.Actor,
      "ActorArticlesConnection": HackersPub.Objects.ActorArticlesConnection,
      "ActorArticlesConnectionEdge": HackersPub.Objects.ActorArticlesConnectionEdge,
      "ActorBlockedActorsConnection": HackersPub.Objects.ActorBlockedActorsConnection,
      "ActorBlockedActorsConnectionEdge": HackersPub.Objects.ActorBlockedActorsConnectionEdge,
      "ActorField": HackersPub.Objects.ActorField,
      "ActorFolloweesConnection": HackersPub.Objects.ActorFolloweesConnection,
      "ActorFolloweesConnectionEdge": HackersPub.Objects.ActorFolloweesConnectionEdge,
      "ActorFollowersConnection": HackersPub.Objects.ActorFollowersConnection,
      "ActorFollowersConnectionEdge": HackersPub.Objects.ActorFollowersConnectionEdge,
      "ActorNotesConnection": HackersPub.Objects.ActorNotesConnection,
      "ActorNotesConnectionEdge": HackersPub.Objects.ActorNotesConnectionEdge,
      "ActorPostsConnection": HackersPub.Objects.ActorPostsConnection,
      "ActorPostsConnectionEdge": HackersPub.Objects.ActorPostsConnectionEdge,
      "ActorSuspendedError": HackersPub.Objects.ActorSuspendedError,
      "AddReactionToPostPayload": HackersPub.Objects.AddReactionToPostPayload,
      "Article": HackersPub.Objects.Article,
      "ArticleContent": HackersPub.Objects.ArticleContent,
      "ArticleDraft": HackersPub.Objects.ArticleDraft,
      "ArticleDraftConflictError": HackersPub.Objects.ArticleDraftConflictError,
      "ArticleSourceRevision": HackersPub.Objects.ArticleSourceRevision,
      "ArticleTranslationSourceChangedNotification": HackersPub.Objects.ArticleTranslationSourceChangedNotification,
      "AttachArticleDraftMediumPayload": HackersPub.Objects.AttachArticleDraftMediumPayload,
      "AttachArticleSourceMediumPayload": HackersPub.Objects.AttachArticleSourceMediumPayload,
      "BlockActorPayload": HackersPub.Objects.BlockActorPayload,
      "BookmarkPostPayload": HackersPub.Objects.BookmarkPostPayload,
      "ContentSnapshot": HackersPub.Objects.ContentSnapshot,
      "CreateNotePayload": HackersPub.Objects.CreateNotePayload,
      "CustomEmoji": HackersPub.Objects.CustomEmoji,
      "CustomEmojiReactionGroup": HackersPub.Objects.CustomEmojiReactionGroup,
      "DeleteAccountPayload": HackersPub.Objects.DeleteAccountPayload,
      "DeleteArticleDraftPayload": HackersPub.Objects.DeleteArticleDraftPayload,
      "DeletePostPayload": HackersPub.Objects.DeletePostPayload,
      "DuplicateReportError": HackersPub.Objects.DuplicateReportError,
      "EmailLoginUnavailableError": HackersPub.Objects.EmailLoginUnavailableError,
      "EmojiReactionGroup": HackersPub.Objects.EmojiReactionGroup,
      "EmptySearchQueryError": HackersPub.Objects.EmptySearchQueryError,
      "FinishMediumUploadPayload": HackersPub.Objects.FinishMediumUploadPayload,
      "Flag": HackersPub.Objects.Flag,
      "FlagAction": HackersPub.Objects.FlagAction,
      "FlagAppeal": HackersPub.Objects.FlagAppeal,
      "FlagCase": HackersPub.Objects.FlagCase,
      "FollowActorPayload": HackersPub.Objects.FollowActorPayload,
      "FollowNotification": HackersPub.Objects.FollowNotification,
      "Instance": HackersPub.Objects.Instance,
      "InvalidInputError": HackersPub.Objects.InvalidInputError,
      "InvitationDistribution": HackersPub.Objects.InvitationDistribution,
      "InvitationGrantedNotification": HackersPub.Objects.InvitationGrantedNotification,
      "InvitationLink": HackersPub.Objects.InvitationLink,
      "LastOrganizationAdminError": HackersPub.Objects.LastOrganizationAdminError,
      "LastOrganizationMemberError": HackersPub.Objects.LastOrganizationMemberError,
      "LlmTranslationNotAllowedError": HackersPub.Objects.LlmTranslationNotAllowedError,
      "LoginChallenge": HackersPub.Objects.LoginChallenge,
      "LoginEmailDeliveryFailedError": HackersPub.Objects.LoginEmailDeliveryFailedError,
      "LoginRateLimitedError": HackersPub.Objects.LoginRateLimitedError,
      "Medium": HackersPub.Objects.Medium,
      "MediumUploadHeader": HackersPub.Objects.MediumUploadHeader,
      "MentionNotification": HackersPub.Objects.MentionNotification,
      "ModerationNotification": HackersPub.Objects.ModerationNotification,
      "Mutation": HackersPub.Objects.Mutation,
      "NewsExcludedPattern": HackersPub.Objects.NewsExcludedPattern,
      "NewsScoreStatus": HackersPub.Objects.NewsScoreStatus,
      "NewsSourceBreakdown": HackersPub.Objects.NewsSourceBreakdown,
      "NotAuthenticatedError": HackersPub.Objects.NotAuthenticatedError,
      "NotAuthorizedError": HackersPub.Objects.NotAuthorizedError,
      "Note": HackersPub.Objects.Note,
      "NotificationActorsConnection": HackersPub.Objects.NotificationActorsConnection,
      "NotificationActorsConnectionEdge": HackersPub.Objects.NotificationActorsConnectionEdge,
      "OrganizationConversionRequest": HackersPub.Objects.OrganizationConversionRequest,
      "OrganizationConversionRequestNotification": HackersPub.Objects.OrganizationConversionRequestNotification,
      "OrganizationInvitationNotification": HackersPub.Objects.OrganizationInvitationNotification,
      "OrganizationMembership": HackersPub.Objects.OrganizationMembership,
      "OrganizationMembershipError": HackersPub.Objects.OrganizationMembershipError,
      "OrganizationPermissionError": HackersPub.Objects.OrganizationPermissionError,
      "PageInfo": HackersPub.Objects.PageInfo,
      "Passkey": HackersPub.Objects.Passkey,
      "PasskeyRegistrationResult": HackersPub.Objects.PasskeyRegistrationResult,
      "Poll": HackersPub.Objects.Poll,
      "PollEndedNotification": HackersPub.Objects.PollEndedNotification,
      "PollOption": HackersPub.Objects.PollOption,
      "PollOptionVotesConnection": HackersPub.Objects.PollOptionVotesConnection,
      "PollVotersConnection": HackersPub.Objects.PollVotersConnection,
      "PostAncestorsConnection": HackersPub.Objects.PostAncestorsConnection,
      "PostAncestorsConnectionEdge": HackersPub.Objects.PostAncestorsConnectionEdge,
      "PostEngagementStats": HackersPub.Objects.PostEngagementStats,
      "PostLink": HackersPub.Objects.PostLink,
      "PostLinkImage": HackersPub.Objects.PostLinkImage,
      "PostLinkSharingPostsConnection": HackersPub.Objects.PostLinkSharingPostsConnection,
      "PostLinkSharingPostsConnectionEdge": HackersPub.Objects.PostLinkSharingPostsConnectionEdge,
      "PostMedium": HackersPub.Objects.PostMedium,
      "PostMentionsConnection": HackersPub.Objects.PostMentionsConnection,
      "PostMentionsConnectionEdge": HackersPub.Objects.PostMentionsConnectionEdge,
      "PostQuotesConnection": HackersPub.Objects.PostQuotesConnection,
      "PostQuotesConnectionEdge": HackersPub.Objects.PostQuotesConnectionEdge,
      "PostRepliesConnection": HackersPub.Objects.PostRepliesConnection,
      "PostRepliesConnectionEdge": HackersPub.Objects.PostRepliesConnectionEdge,
      "PostSharesConnection": HackersPub.Objects.PostSharesConnection,
      "PostSharesConnectionEdge": HackersPub.Objects.PostSharesConnectionEdge,
      "PublishArticleDraftPayload": HackersPub.Objects.PublishArticleDraftPayload,
      "Query": HackersPub.Objects.Query,
      "QueryBookmarksConnection": HackersPub.Objects.QueryBookmarksConnection,
      "QueryBookmarksConnectionEdge": HackersPub.Objects.QueryBookmarksConnectionEdge,
      "QueryNewsStoriesConnection": HackersPub.Objects.QueryNewsStoriesConnection,
      "QueryNewsStoriesConnectionEdge": HackersPub.Objects.QueryNewsStoriesConnectionEdge,
      "QueryPersonalTimelineConnection": HackersPub.Objects.QueryPersonalTimelineConnection,
      "QueryPersonalTimelineConnectionEdge": HackersPub.Objects.QueryPersonalTimelineConnectionEdge,
      "QueryPublicTimelineConnection": HackersPub.Objects.QueryPublicTimelineConnection,
      "QueryPublicTimelineConnectionEdge": HackersPub.Objects.QueryPublicTimelineConnectionEdge,
      "QuerySearchPostConnection": HackersPub.Objects.QuerySearchPostConnection,
      "QuerySearchPostConnectionEdge": HackersPub.Objects.QuerySearchPostConnectionEdge,
      "Question": HackersPub.Objects.Question,
      "QuoteNotification": HackersPub.Objects.QuoteNotification,
      "QuotedPostUpdatedNotification": HackersPub.Objects.QuotedPostUpdatedNotification,
      "ReactNotification": HackersPub.Objects.ReactNotification,
      "Reaction": HackersPub.Objects.Reaction,
      "ReactionGroupReactorsConnection": HackersPub.Objects.ReactionGroupReactorsConnection,
      "ReactionGroupReactorsConnectionEdge": HackersPub.Objects.ReactionGroupReactorsConnectionEdge,
      "RecomputeNewsScoresPayload": HackersPub.Objects.RecomputeNewsScoresPayload,
      "RegisterPushNotificationTargetPayload": HackersPub.Objects.RegisterPushNotificationTargetPayload,
      "RelaySubscription": HackersPub.Objects.RelaySubscription,
      "RemoveFollowerPayload": HackersPub.Objects.RemoveFollowerPayload,
      "RemoveNewsExcludedPatternPayload": HackersPub.Objects.RemoveNewsExcludedPatternPayload,
      "RemoveReactionFromPostPayload": HackersPub.Objects.RemoveReactionFromPostPayload,
      "ReplyNotification": HackersPub.Objects.ReplyNotification,
      "RequestArticleTranslationPayload": HackersPub.Objects.RequestArticleTranslationPayload,
      "SaveArticleDraftPayload": HackersPub.Objects.SaveArticleDraftPayload,
      "SearchedObject": HackersPub.Objects.SearchedObject,
      "Session": HackersPub.Objects.Session,
      "ShareNotification": HackersPub.Objects.ShareNotification,
      "SharePostPayload": HackersPub.Objects.SharePostPayload,
      "SharedPostDeletionNotAllowedError": HackersPub.Objects.SharedPostDeletionNotAllowedError,
      "SharedPostUpdatedNotification": HackersPub.Objects.SharedPostUpdatedNotification,
      "StartMediumUploadPayload": HackersPub.Objects.StartMediumUploadPayload,
      "UnblockActorPayload": HackersPub.Objects.UnblockActorPayload,
      "UnbookmarkPostPayload": HackersPub.Objects.UnbookmarkPostPayload,
      "UnfollowActorPayload": HackersPub.Objects.UnfollowActorPayload,
      "UnregisterPushNotificationTargetPayload": HackersPub.Objects.UnregisterPushNotificationTargetPayload,
      "UnsharePostPayload": HackersPub.Objects.UnsharePostPayload,
      "UpdateAccountPayload": HackersPub.Objects.UpdateAccountPayload,
      "UpdateArticlePayload": HackersPub.Objects.UpdateArticlePayload,
      "VoteOnPollPayload": HackersPub.Objects.VoteOnPollPayload
    ]

    @_spi(Execution) public static func objectType(forTypename typename: String) -> ApolloAPI.Object? {
      objectTypeMap[typename]
    }
  }

  nonisolated enum Objects {}
  nonisolated enum Interfaces {}
  nonisolated enum Unions {}

}