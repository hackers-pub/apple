import SwiftUI

/// The article whose translations need a review, and in which languages.
struct NotificationArticleView: View {
    let title: String?
    let languages: [String]
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title ?? NSLocalizedString("notifications.article.untitled", comment: "Article without a title"))
                    .font(.subheadline.bold())
                    .lineLimit(2)
                if !languages.isEmpty {
                    Text(languages, format: .list(type: .and, width: .narrow))
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
            }
            .multilineTextAlignment(.leading)
            .notificationCard()
        }
        .buttonStyle(.plain)
        .accessibilityHint(NSLocalizedString("notifications.post.open", comment: "Open post"))
    }
}

struct NotificationUnavailableText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondaryText)
            .italic()
    }
}

extension View {
    /// The background of content that a notification refers to.
    func notificationCard() -> some View {
        frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(10)
            .background(Color.gray.opacity(0.08), in: .rect(cornerRadius: 8))
            .contentShape(.rect(cornerRadius: 8))
    }
}
