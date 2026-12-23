import SwiftUI

struct SearchResultRow: View {
    let result: SearchResultType
    @ScaledMetric(relativeTo: .headline) private var iconSize = 50.0

    var body: some View {
        switch result {
        case let .post(post):
            PostView(post: post, contentRenderMode: .lightweightText)

        case let .resolvedPost(id, url):
            HStack(spacing: 12) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.title2)
                    .foregroundStyle(.secondaryText)
                    .frame(width: iconSize, height: iconSize)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(NSLocalizedString("search.resolvedPost", comment: "Resolved search post result title"))
                        .font(.headline)
                    Text(url)
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                        .lineLimit(2)
                }
                .multilineTextAlignment(.leading)
            }
            .accessibilityIdentifier("search.result.resolved.\(id)")

        case let .actor(actor):
            NavigationLink(value: result.navigationPlan.destination) {
                HStack(spacing: 12) {
                    ActorAvatar(url: actor.avatarURL, size: 50)

                    VStack(alignment: .leading, spacing: 4) {
                        if let name = actor.name {
                            CustomEmojiText(text: name, emoji: actor.nameEmoji)
                                .font(.headline)
                        }
                        Text(actor.handle)
                            .font(.subheadline)
                            .foregroundStyle(.secondaryText)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(actorAccessibilityLabel(actor))
            .accessibilityIdentifier("search.result.actor.\(actor.id)")
        }
    }

    private func actorAccessibilityLabel(_ actor: SearchActor) -> String {
        [actor.name, actor.handle]
            .compactMap(\.self)
            .joined(separator: ", ")
    }
}
