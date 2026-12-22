import SwiftUI

struct RepostIndicator: View {
    let actor: any ActorProtocol
    let enableSneakPeek: Bool
    var prefersPlainTextName = false

    @Environment(NavigationCoordinator.self) private var navigationCoordinator

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.2.squarepath")
                .accessibilityHidden(true)

            Button(action: openProfile) {
                HStack(spacing: 6) {
                    ActorAvatar(url: actor.avatarUrl, size: 16)
                    ActorNameText(
                        name: actor.name ?? actor.handle,
                        font: .caption,
                        prefersPlainText: prefersPlainTextName || actor.name == nil
                    )
                    .lineLimit(1)
                    .truncationMode(.tail)
                }
                .font(.caption)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .profileSneakPeek(handle: enableSneakPeek ? actor.handle : nil)

            Text(PostL10n.reposted)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func openProfile() {
        navigationCoordinator.navigateToProfile(handle: actor.handle)
    }
}
