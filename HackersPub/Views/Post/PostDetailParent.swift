import SwiftUI

/// The post that a reply answers.
struct PostDetailParent: View {
    let parent: HackersPub.PostFields

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PostDetailCard(post: parent, showsQuotedPost: false)

            HStack(spacing: 4) {
                Image(systemName: "arrowshape.turn.up.left")
                    .accessibilityHidden(true)
                Text(PostL10n.replyingTo)
                Text(parent.actor.handle)
                    .fontWeight(.semibold)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal)
    }
}
