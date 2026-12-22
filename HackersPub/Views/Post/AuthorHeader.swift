import SwiftUI

/// A post's author. Avatar, name and handle are one button that opens the profile.
struct AuthorHeader: View {
    enum Style {
        /// The author of a feed row.
        case feed
        /// The author of a quoted post.
        case quoted
        /// The author of the post that a detail screen shows.
        case detail
        /// The author of a related post inside a detail screen.
        case detailCard
    }

    let actor: any ActorProtocol
    let style: Style
    var prefersPlainTextName = false
    var enableSneakPeek = false

    @Environment(NavigationCoordinator.self) private var navigationCoordinator

    var body: some View {
        Button(action: openProfile) {
            HStack(spacing: 8) {
                ActorAvatar(url: actor.avatarUrl, size: style.avatarSize)

                VStack(alignment: .leading, spacing: 2) {
                    if let name = actor.name {
                        ActorNameText(name: name, font: style.nameFont, prefersPlainText: prefersPlainTextName)
                            .fontWeight(style.nameWeight)
                    }
                    Text(actor.handle)
                        .font(style.handleFont)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(style.lineLimit)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 8)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .profileSneakPeek(handle: enableSneakPeek ? actor.handle : nil)
    }

    private func openProfile() {
        navigationCoordinator.navigateToProfile(handle: actor.handle)
    }
}

private extension AuthorHeader.Style {
    var avatarSize: CGFloat {
        switch self {
        case .feed, .detailCard: 40
        case .quoted: 32
        case .detail: 48
        }
    }

    var nameFont: Font {
        switch self {
        case .feed, .detail: .headline
        case .quoted, .detailCard: .subheadline
        }
    }

    var nameWeight: Font.Weight? {
        switch self {
        case .feed, .quoted: .bold
        case .detail: nil
        case .detailCard: .semibold
        }
    }

    var handleFont: Font {
        switch self {
        case .feed, .detail: .subheadline
        case .quoted, .detailCard: .caption
        }
    }

    var lineLimit: Int? {
        switch self {
        case .feed, .quoted: 1
        case .detail, .detailCard: nil
        }
    }
}
