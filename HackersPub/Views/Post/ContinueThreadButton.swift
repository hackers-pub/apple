import SwiftUI

/// Opens a reply that was answered itself, because the list shows one level only.
struct ContinueThreadButton: View {
    let postID: String

    @Environment(NavigationCoordinator.self) private var navigationCoordinator

    var body: some View {
        Button(action: open) {
            Label(PostL10n.continueThread, systemImage: "text.bubble")
                .font(.subheadline)
                .minimumHitTarget()
        }
        .buttonStyle(.borderless)
    }

    private func open() {
        navigationCoordinator.navigateToPost(id: postID)
    }
}
