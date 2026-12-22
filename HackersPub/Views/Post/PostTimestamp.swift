import SwiftUI

/// When a post was published, and who can see it.
struct PostTimestamp: View {
    let text: String
    let visibility: PostVisibilityKind
    /// Feeds mark only posts that not everyone can see.
    var showsEveryVisibility = false

    var body: some View {
        HStack(spacing: 6) {
            Text(text)
            if showsEveryVisibility || visibility.isRestricted {
                Image(systemName: visibility.systemImage)
                    .accessibilityLabel(visibility.accessibilityLabel)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
    }
}

extension PostVisibilityKind {
    var isRestricted: Bool {
        switch self {
        case .public, .unlisted, .unknown: false
        case .followers, .direct, .none: true
        }
    }

    var systemImage: String {
        switch self {
        case .public: "globe"
        case .unlisted: "lock.open"
        case .followers, .none: "lock.fill"
        case .direct: "envelope.fill"
        case .unknown: "questionmark"
        }
    }

    var accessibilityLabel: String {
        String(
            format: NSLocalizedString("post.visibility.accessibilityFormat", comment: "Who can see a post"),
            name
        )
    }

    private var name: String {
        switch self {
        case .public: NSLocalizedString("compose.visibility.public", comment: "Public visibility")
        case .unlisted: NSLocalizedString("compose.visibility.unlisted", comment: "Unlisted visibility")
        case .followers: NSLocalizedString("compose.visibility.followers", comment: "Followers visibility")
        case .direct: NSLocalizedString("compose.visibility.direct", comment: "Direct visibility")
        case .none: NSLocalizedString("post.visibility.authorOnly", comment: "Only the author sees the post")
        case .unknown: NSLocalizedString("post.visibility.unknown", comment: "The app does not know the visibility")
        }
    }
}
