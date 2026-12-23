import Foundation
import Kingfisher
import SwiftUI

typealias NotificationItem = HackersPub.NotificationsQuery.Data.Viewer.Notifications.Edge.Node

func notificationActorName(_ actor: NotificationItem.Actors.Edge.Node) -> String {
    ActorNameFormatter.plain(name: actor.name, rawName: actor.rawName, handle: actor.handle)
}

enum NotificationNavigationAction {
    case profile(handle: String)
    case post(id: String)
}

struct NotificationRowView: View {
    let notification: NotificationItem
    let invitations: NotificationInvitations?
    let navigate: (NotificationNavigationAction) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.postInteractionStore) private var store

    /// Large text gets the width beside the avatar as well.
    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
    }

    /// The custom emoji in the names that the message mentions.
    private var nameEmoji: [String: URL] {
        notification.actors.edges.reduce(into: [:]) { emoji, edge in
            emoji.merge(HTMLCustomEmoji.sources(in: edge.node.name)) { first, _ in first }
        }
    }

    var body: some View {
        let presentation = NotificationRowPresentation(notification)
        layout {
            if let firstActor = notification.actors.edges.first?.node {
                Button {
                    navigate(.profile(handle: firstActor.handle))
                } label: {
                    ActorAvatar(url: firstActor.avatarUrl, size: 40)
                        .minimumHitTarget()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(notificationActorName(firstActor))
            }

            VStack(alignment: .leading, spacing: 4) {
                if let presentation {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        NotificationIcon(notification: notification, presentation: presentation)
                        CustomEmojiText(text: presentation.message(for: notification), emoji: nameEmoji)
                            .font(.subheadline)
                    }
                    attachment(presentation.currentAttachment(in: store))
                } else {
                    Text(NSLocalizedString("notifications.unknownType", comment: "Unknown notification type"))
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                }

                Text(DateFormatHelper.relativeTime(from: notification.created))
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func attachment(_ attachment: NotificationRowPresentation.Attachment) -> some View {
        switch attachment {
        case .none:
            EmptyView()
        case .unavailable:
            NotificationUnavailableText(
                text: NSLocalizedString("notifications.postUnavailable", comment: "Post unavailable")
            )
        case let .preview(preview):
            NotificationPostPreviewView(preview: preview) { action in
                switch action {
                case let .openDetail(postID):
                    navigate(.post(id: postID))
                }
            }
        case let .article(id, title, languages):
            NotificationArticleView(title: title, languages: languages) {
                navigate(.post(id: id))
            }
        case .deletedArticle:
            NotificationUnavailableText(
                text: NSLocalizedString("notifications.article.unavailable", comment: "The article was deleted")
            )
        case let .invitation(invitation):
            NotificationInvitationView(
                notificationID: notification.id,
                invitation: invitation,
                invitations: invitations,
                openProfile: { navigate(.profile(handle: $0)) }
            )
        case .withdrawnInvitation:
            NotificationUnavailableText(
                text: NSLocalizedString("notifications.invitation.unavailable", comment: "Invitation was withdrawn")
            )
        }
    }
}

/// The icon of a notification's type. A reaction shows its emoji instead.
private struct NotificationIcon: View {
    let notification: NotificationItem
    let presentation: NotificationRowPresentation
    @ScaledMetric(relativeTo: .subheadline) private var size = 20.0

    var body: some View {
        Group {
            if let emoji = notification.asReactNotification?.emoji {
                Text(emoji)
                    .font(.subheadline)
            } else if let customEmoji = notification.asReactNotification?.customEmoji {
                KFImage(URL(string: customEmoji.imageUrl))
                    .placeholder {
                        Text(customEmoji.name)
                            .font(.caption)
                    }
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
                    // Sits on the text line like the symbols do.
                    .alignmentGuide(.firstTextBaseline) { $0.height * 0.8 }
                    .accessibilityLabel(customEmoji.name)
            } else {
                Image(systemName: presentation.icon)
                    .font(.subheadline)
                    .foregroundStyle(presentation.color)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: size)
    }
}
