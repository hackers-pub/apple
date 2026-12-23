import SwiftUI

/// Stands in for a quoted post or a post higher up in a thread that was deleted or
/// whose author the viewer blocks.
struct UnavailablePostCard: View {
    var body: some View {
        Label(PostL10n.postUnavailable, systemImage: "eye.slash")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Color.gray.opacity(0.1))
            .clipShape(.rect(cornerRadius: 8))
    }
}
