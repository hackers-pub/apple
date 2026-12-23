import Kingfisher
import SwiftUI

struct NotificationPostPreviewView: View {
    private let presentation: NotificationPostPreviewPresentation
    private let onAction: (NotificationPostPreviewAction) -> Void

    init(preview: any PostPreviewProtocol, onAction: @escaping (NotificationPostPreviewAction) -> Void) {
        presentation = NotificationPostPreviewPresentation(preview: preview)
        self.onAction = onAction
    }

    var body: some View {
        if let action = presentation.action {
            Button {
                onAction(action)
            } label: {
                NotificationPostPreviewCard(presentation: presentation)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityHint(NSLocalizedString("notifications.post.open", comment: "Open post"))
        } else {
            NotificationPostPreviewCard(presentation: presentation)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(accessibilityLabel)
        }
    }

    private var accessibilityLabel: String {
        let fallback = NSLocalizedString("notifications.post.previewUnavailable", comment: "Unavailable post preview")
        return presentation.accessibilityLabel.isEmpty ? fallback : presentation.accessibilityLabel
    }
}

private struct NotificationPostPreviewCard: View {
    let presentation: NotificationPostPreviewPresentation
    @Environment(\.displayScale) private var displayScale
    private let thumbnailHeight: CGFloat = 120

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if presentation.authorName != nil || presentation.published != nil {
                NotificationPostPreviewHeader(presentation: presentation)
            }

            if let title = presentation.title {
                Text(title)
                    .font(.subheadline.bold())
                    .lineLimit(2)
            }

            if presentation.isSensitive {
                Label(NSLocalizedString("sensitive.post.title", comment: "Hidden post heading"), systemImage: "eye.slash")
                    .font(.caption.bold())
            }

            if let body = presentation.body {
                Text(body)
                    .font(.caption)
                    .foregroundStyle(.secondaryText)
                    .lineLimit(3)
            } else if !presentation.isSensitive {
                NotificationUnavailableText(
                    text: NSLocalizedString("notifications.post.previewUnavailable", comment: "Unavailable post preview")
                )
            }

            if let thumbnailURL = presentation.thumbnailURL {
                // Wide enough for the crop of most pictures in a phone's row.
                KFImage(thumbnailURL)
                    .placeholder { Color.gray.opacity(0.15) }
                    .downsampled(toPoints: CGSize(width: 400, height: 400), scale: displayScale)
                    .cancelOnDisappear(true)
                    .resizable()
                    .scaledToFill()
                    .frame(minWidth: 0, maxWidth: .infinity)
                    .frame(height: thumbnailHeight)
                    .clipShape(.rect(cornerRadius: 6))
                    .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .notificationCard()
    }
}

private struct NotificationPostPreviewHeader: View {
    let presentation: NotificationPostPreviewPresentation
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption) private var avatarSize = 20.0

    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 6))
    }

    var body: some View {
        layout {
            if let avatarURL = presentation.authorAvatarURL {
                ActorAvatar(url: avatarURL.absoluteString, size: avatarSize)
            }
            if let name = presentation.authorName {
                CustomEmojiText(text: name, emoji: presentation.authorNameEmoji)
                    .bold()
            }
            if let handle = presentation.authorHandle {
                Text(handle)
                    .foregroundStyle(.secondaryText)
            }
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 0)
            }
            if let published = presentation.published {
                Text(DateFormatHelper.relativeTime(from: published))
                    .foregroundStyle(.secondaryText)
                    .layoutPriority(1)
            }
        }
        .font(.caption)
        .lineLimit(1)
    }
}
