import SwiftUI

/// What a notification row shows, chosen by the notification's type.
struct NotificationRowPresentation {
    enum Post {
        /// The notification is not about a post.
        case none
        /// It is, but the post is gone or hidden from the viewer.
        case unavailable
        case preview(NotificationPostPreview)

        init(_ fields: HackersPub.NotificationPostPreviewFields?) {
            self = fields.map { .preview(NotificationPostPreview($0)) } ?? .unavailable
        }
    }

    let kind: NotificationMessageKind
    let icon: String
    let color: Color
    let post: Post

    /// `nil` for a type that this version does not know.
    init?(_ notification: NotificationItem) {
        if notification.asFollowNotification != nil {
            self.init(.followed, icon: "person.badge.plus", color: .blue)
        } else if let mention = notification.asMentionNotification {
            self.init(.mentioned, icon: "at", color: .purple,
                      post: Post(mention.post?.fragments.notificationPostPreviewFields))
        } else if let reply = notification.asReplyNotification {
            self.init(.replied, icon: "arrowshape.turn.up.left", color: .green,
                      post: Post(reply.post?.fragments.notificationPostPreviewFields))
        } else if let quote = notification.asQuoteNotification {
            self.init(.quoted, icon: "quote.bubble", color: .orange,
                      post: Post(quote.post?.fragments.notificationPostPreviewFields))
        } else if let reaction = notification.asReactNotification {
            self.init(.reacted, icon: "heart", color: .red,
                      post: Post(reaction.post?.fragments.notificationPostPreviewFields))
        } else if let share = notification.asShareNotification {
            self.init(.shared, icon: "arrow.2.squarepath", color: .blue,
                      post: Post(share.post?.fragments.notificationPostPreviewFields))
        } else if let poll = notification.asPollEndedNotification {
            self.init(.pollEnded, icon: "chart.bar", color: .indigo,
                      post: Post(poll.post?.fragments.notificationPostPreviewFields))
        } else if let update = notification.asSharedPostUpdatedNotification {
            self.init(.sharedPostUpdated, icon: "arrow.2.squarepath", color: .blue,
                      post: Post(update.post?.fragments.notificationPostPreviewFields))
        } else if let update = notification.asQuotedPostUpdatedNotification {
            self.init(.quotedPostUpdated, icon: "quote.bubble", color: .orange,
                      post: Post(update.post?.fragments.notificationPostPreviewFields))
        } else if notification.asOrganizationInvitationNotification != nil {
            self.init(.organizationInvitation, icon: "building.2", color: .blue)
        } else if notification.asOrganizationConversionRequestNotification != nil {
            self.init(.organizationConversionRequest, icon: "arrow.triangle.2.circlepath", color: .purple)
        } else {
            return nil
        }
    }

    private init(_ kind: NotificationMessageKind, icon: String, color: Color, post: Post = .none) {
        self.kind = kind
        self.icon = icon
        self.color = color
        self.post = post
    }

    func message(for notification: NotificationItem) -> NotificationFormattedMessage {
        NotificationMessageFormatter.format(
            actors: notification.actors.edges.map {
                NotificationActorDisplayName(nameHTML: $0.node.name, handle: $0.node.handle)
            },
            kind: kind,
            hasMoreActors: notification.actors.pageInfo.hasNextPage
        )
    }
}
