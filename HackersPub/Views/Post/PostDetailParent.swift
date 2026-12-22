import SwiftUI

/// A post higher up in a thread, which the next one answers.
struct PostDetailParent: View {
    let parent: HackersPub.PostFields
    let isUnavailable: Bool

    @Environment(\.postInteractionStore) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // Large text leaves no room for the words and the handle in one line.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 4))

        VStack(alignment: .leading, spacing: 16) {
            if isUnavailable {
                UnavailablePostCard()
            } else {
                PostDetailCard(post: parent, interactions: store.entry(showing: parent), showsQuotedPost: false)

                layout {
                    HStack(spacing: 4) {
                        Image(systemName: "arrowshape.turn.up.left")
                            .accessibilityHidden(true)
                        Text(PostL10n.replyingTo)
                    }
                    Text(parent.actor.handle)
                        .fontWeight(.semibold)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
    }
}
