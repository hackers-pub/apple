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
    let navigate: (NotificationNavigationAction) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                if let firstActor = notification.actors.edges.first?.node {
                    Button {
                        navigate(.profile(handle: firstActor.handle))
                    } label: {
                        KFImage(URL(string: firstActor.avatarUrl))
                            .placeholder {
                                Color.gray.opacity(0.2)
                            }
                            .resizable()
                            .scaledToFill()
                            .frame(width: 40, height: 40)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(notificationActorName(firstActor))
                }

                VStack(alignment: .leading, spacing: 4) {
                    notificationContent

                    Text(DateFormatHelper.relativeTime(from: notification.created))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var notificationContent: some View {
        if let presentation = NotificationRowPresentation(notification) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 12) {
                    icon(for: presentation)
                        .frame(width: 20, height: 20)
                    Text(presentation.message(for: notification))
                        .font(.subheadline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                switch presentation.post {
                case .none:
                    EmptyView()
                case .unavailable:
                    unavailablePostText
                case let .preview(preview):
                    notificationPreview(preview)
                }
            }
        } else {
            Text(NSLocalizedString("notifications.unknownType", comment: "Unknown notification type"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    /// A reaction shows its emoji in place of the icon.
    @ViewBuilder
    private func icon(for presentation: NotificationRowPresentation) -> some View {
        if let emoji = notification.asReactNotification?.emoji {
            Text(emoji)
                .font(.body)
        } else if let customEmoji = notification.asReactNotification?.customEmoji {
            KFImage(URL(string: customEmoji.imageUrl))
                .placeholder {
                    Text(customEmoji.name)
                        .font(.caption)
                }
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: presentation.icon)
                .foregroundStyle(presentation.color)
        }
    }

    private func notificationPreview(_ preview: NotificationPostPreview) -> some View {
        NotificationPostPreviewView(preview: preview) { action in
            switch action {
            case let .openDetail(postID):
                navigate(.post(id: postID))
            }
        }
    }

    private var unavailablePostText: some View {
        Text(NSLocalizedString("notifications.postUnavailable", comment: "Post unavailable"))
            .font(.caption)
            .foregroundStyle(.secondary)
            .italic()
            .padding(.leading, 32)
    }
}

private struct NotificationPostPreviewView: View {
    let presentation: NotificationPostPreviewPresentation
    let onAction: (NotificationPostPreviewAction) -> Void

    init(preview: any PostPreviewProtocol, onAction: @escaping (NotificationPostPreviewAction) -> Void) {
        presentation = NotificationPostPreviewPresentation(preview: preview)
        self.onAction = onAction
    }

    var body: some View {
        if let action = presentation.action {
            Button {
                onAction(action)
            } label: {
                cardContent
            }
            .buttonStyle(.plain)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityHint(NSLocalizedString("notifications.post.open", comment: "Open post"))
        } else {
            cardContent
                .accessibilityElement(children: .combine)
                .accessibilityLabel(accessibilityLabel)
        }
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            if presentation.authorName != nil || presentation.published != nil {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if let authorName = presentation.authorName {
                        if let avatarURL = presentation.authorAvatarURL {
                            KFImage(avatarURL)
                                .placeholder { Color.gray.opacity(0.2) }
                                .resizable()
                                .scaledToFill()
                                .frame(width: 20, height: 20)
                                .clipShape(Circle())
                                .accessibilityHidden(true)
                        }
                        Text(authorName)
                            .font(.caption)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                    }
                    if let authorHandle = presentation.authorHandle {
                        Text(authorHandle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if let published = presentation.published {
                        Text(DateFormatHelper.relativeTime(from: published))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            if let title = presentation.title {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if presentation.isSensitive {
                Label(NSLocalizedString("sensitive.post.title", comment: "Hidden post heading"), systemImage: "eye.slash")
                    .font(.caption.bold())
            }

            if let body = presentation.body {
                Text(body)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if !presentation.isSensitive {
                Text(NSLocalizedString("notifications.post.previewUnavailable", comment: "Unavailable post preview"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .italic()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let thumbnailURL = presentation.thumbnailURL {
                KFImage(thumbnailURL)
                    .placeholder { Color.gray.opacity(0.15) }
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 120)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(10)
        .background(Color.gray.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        .contentShape(RoundedRectangle(cornerRadius: 8))
    }

    private var accessibilityLabel: String {
        let fallback = NSLocalizedString("notifications.post.previewUnavailable", comment: "Unavailable post preview")
        return presentation.accessibilityLabel.isEmpty ? fallback : presentation.accessibilityLabel
    }
}
