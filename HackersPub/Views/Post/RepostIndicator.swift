import SwiftUI

struct RepostIndicator: View {
    let actor: any ActorProtocol
    let enableSneakPeek: Bool

    @Environment(NavigationCoordinator.self) private var navigationCoordinator
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption) private var avatarSize = 16.0

    var body: some View {
        // Large text leaves no room for the name and the word in one line.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 6))

        layout {
            HStack(spacing: 6) {
                Image(systemName: "arrow.2.squarepath")
                    .accessibilityHidden(true)

                Button(action: openProfile) {
                    HStack(spacing: 6) {
                        ActorAvatar(url: actor.avatarUrl, size: avatarSize)
                        Text(verbatim: actor.plainName)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .minimumHitTarget()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(actor.plainName)
                .profileSneakPeek(handle: enableSneakPeek ? actor.handle : nil)
            }

            Text(PostL10n.reposted)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func openProfile() {
        navigationCoordinator.navigateToProfile(handle: actor.handle)
    }
}
