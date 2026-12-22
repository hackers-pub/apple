import SwiftUI

/// What a notification row shows, chosen by the notification's type.
struct NotificationRowPresentation {
    enum Message: Equatable {
        /// Who did it, and what.
        case actors(NotificationMessageKind)
        /// The original of an article changed after it was translated.
        case translationSourceChanged(needsReview: Bool)
        /// `grantedBy` is `nil` for an automatic grant.
        case invitationsGranted(Int, grantedBy: String?)
    }

    /// What the notification refers to, shown below its message.
    enum Attachment {
        case none
        /// The post is gone or hidden from the viewer.
        case unavailable
        case preview(NotificationPostPreview)
        case article(id: String, title: String?, languages: [String])
        case deletedArticle
        case invitation(OrganizationInvitation)
        case withdrawnInvitation

        init(_ fields: HackersPub.NotificationPostPreviewFields?) {
            self = fields.map { .preview(NotificationPostPreview($0)) } ?? .unavailable
        }
    }

    let message: Message
    let icon: String
    let color: Color
    let attachment: Attachment

    /// `nil` for a type that this version does not know.
    init?(_ notification: NotificationItem) {
        if notification.asFollowNotification != nil {
            self.init(.followed, icon: "person.badge.plus", color: .blue)
        } else if let mention = notification.asMentionNotification {
            self.init(.mentioned, icon: "at", color: .purple,
                      attachment: Attachment(mention.post?.fragments.notificationPostPreviewFields))
        } else if let reply = notification.asReplyNotification {
            self.init(.replied, icon: "arrowshape.turn.up.left", color: .green,
                      attachment: Attachment(reply.post?.fragments.notificationPostPreviewFields))
        } else if let quote = notification.asQuoteNotification {
            self.init(.quoted, icon: "quote.bubble", color: .orange,
                      attachment: Attachment(quote.post?.fragments.notificationPostPreviewFields))
        } else if let reaction = notification.asReactNotification {
            self.init(.reacted, icon: "heart", color: .red,
                      attachment: Attachment(reaction.post?.fragments.notificationPostPreviewFields))
        } else if let share = notification.asShareNotification {
            self.init(.shared, icon: "arrow.2.squarepath", color: .blue,
                      attachment: Attachment(share.post?.fragments.notificationPostPreviewFields))
        } else if let poll = notification.asPollEndedNotification {
            self.init(.pollEnded, icon: "chart.bar", color: .indigo,
                      attachment: Attachment(poll.post?.fragments.notificationPostPreviewFields))
        } else if let update = notification.asSharedPostUpdatedNotification {
            self.init(.sharedPostUpdated, icon: "arrow.2.squarepath", color: .blue,
                      attachment: Attachment(update.post?.fragments.notificationPostPreviewFields))
        } else if let update = notification.asQuotedPostUpdatedNotification {
            self.init(.quotedPostUpdated, icon: "quote.bubble", color: .orange,
                      attachment: Attachment(update.post?.fragments.notificationPostPreviewFields))
        } else if let invitation = notification.asOrganizationInvitationNotification {
            self.init(.organizationInvitation, icon: "building.2", color: .blue,
                      attachment: invitation.membership.map { .invitation($0) } ?? .withdrawnInvitation)
        } else if notification.asOrganizationConversionRequestNotification != nil {
            self.init(.organizationConversionRequest, icon: "arrow.triangle.2.circlepath", color: .purple)
        } else if let change = notification.asArticleTranslationSourceChangedNotification {
            self.init(change)
        } else if let grant = notification.asInvitationGrantedNotification {
            self.init(grant, actors: notification.actors)
        } else {
            return nil
        }
    }

    private init(
        _ kind: NotificationMessageKind,
        icon: String,
        color: Color,
        attachment: Attachment = .none
    ) {
        message = .actors(kind)
        self.icon = icon
        self.color = color
        self.attachment = attachment
    }

    private init(_ change: NotificationItem.AsArticleTranslationSourceChangedNotification) {
        // The server sends no languages to someone who may no longer review them.
        message = .translationSourceChanged(needsReview: change.article != nil && !change.languages.isEmpty)
        icon = "character.book.closed"
        color = .teal
        attachment = change.article.map { article in
            .article(
                id: article.id,
                title: article.name.flatMap(nonemptyPreviewText),
                languages: change.languages.map {
                    Locale.autoupdatingCurrent.localizedString(forIdentifier: $0) ?? $0
                }
            )
        } ?? .deletedArticle
    }

    private init(
        _ grant: NotificationItem.AsInvitationGrantedNotification,
        actors: NotificationItem.Actors
    ) {
        let isFromOnePerson = !grant.automatic && actors.edges.count == 1 && !actors.pageInfo.hasNextPage
        let person = isFromOnePerson ? actors.edges.first?.node : nil
        message = .invitationsGranted(grant.amount, grantedBy: person.map(notificationActorName))
        icon = "envelope.open"
        color = .orange
        attachment = .none
    }

    /// The list keeps its rows, so a post can be deleted after the notification was loaded.
    @MainActor
    func currentAttachment(in store: PostInteractionStore) -> Attachment {
        if case let .preview(preview) = attachment, let postID = preview.route?.postID,
           store.deletedPostIDs.contains(postID) {
            return .unavailable
        }
        return attachment
    }

    func message(for notification: NotificationItem) -> String {
        switch message {
        case let .actors(kind):
            NotificationMessageFormatter.format(
                actorNames: notification.actors.edges.map { notificationActorName($0.node) },
                kind: kind,
                hasMoreActors: notification.actors.pageInfo.hasNextPage
            )
        case .translationSourceChanged(needsReview: true):
            NSLocalizedString(
                "notifications.message.translationSourceChanged.review",
                comment: "The original of an article changed; its translations need a review"
            )
        case .translationSourceChanged(needsReview: false):
            NSLocalizedString(
                "notifications.message.translationSourceChanged",
                comment: "The original of a translated article changed"
            )
        case let .invitationsGranted(count, grantedBy: name?):
            String.localizedStringWithFormat(
                NSLocalizedString(
                    "notifications.message.invitationsGranted.byActor",
                    comment: "Plural: a moderator gave the viewer invitations to sign people up"
                ),
                name,
                count
            )
        case let .invitationsGranted(count, grantedBy: nil):
            L10nPlural.string("notifications.message.invitationsGranted", count)
        }
    }
}
