import SwiftUI

/// Post rows and the footer that loads more of them. Place it inside a lazy
/// container.
struct PostRowsView: View {
    let posts: [HackersPub.PostFields]
    let loader: PagedLoader<String>

    var body: some View {
        ForEach(posts, id: \.id) { post in
            VStack(spacing: 0) {
                PostView(
                    post: post,
                    showAuthor: true,
                    enableSneakPeek: true,
                    contentRenderMode: .lightweightText
                )
                .padding()

                Divider()
            }
        }

        PagingFooter(loader: loader)
    }
}
