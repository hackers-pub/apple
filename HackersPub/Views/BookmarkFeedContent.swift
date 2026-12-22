import SwiftUI

typealias BookmarkEdge = HackersPub.BookmarksQuery.Data.Bookmarks.Edge

struct BookmarkFeedContent: View {
    let edges: [BookmarkEdge]
    let isLoading: Bool
    let hasPreviousPage: Bool
    let errorMessage: String?
    let loadNewer: () async -> Void
    let loadMore: () async -> Void
    let refresh: () async -> Void
    let retry: () async -> Void
    let onBookmarkChanged: (String, Bool) -> Void
    let shouldLoadMore: (BookmarkEdge) -> Bool
    @State private var scrollPositionID: String?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if hasPreviousPage && !edges.isEmpty {
                    LoadNewerItemsRow(isLoading: isLoading) {
                        Task {
                            await loadNewer()
                        }
                    }
                    Divider()
                }

                ForEach(edges, id: \.node.id) { edge in
                    // One view per row keeps the scroll target aligned with the post.
                    VStack(spacing: 0) {
                        PostView(
                            post: edge.node.fragments.postFields,
                            showAuthor: true,
                            disableNavigation: false,
                            enableSneakPeek: true,
                            contentRenderMode: .lightweightText,
                            onBookmarkChanged: onBookmarkChanged
                        )
                        .padding()

                        Divider()
                    }
                    .onAppear {
                        guard shouldLoadMore(edge) else { return }

                        Task {
                            await loadMore()
                        }
                    }
                }

                if isLoading && !edges.isEmpty {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                    .padding()
                }

                if let errorMessage, !edges.isEmpty {
                    InlineLoadFailureView(message: errorMessage) {
                        Task {
                            await retry()
                        }
                    }
                }
            }
            .scrollTargetLayout()
        }
        .scrollPosition(id: $scrollPositionID)
        .refreshable {
            await refresh()
        }
    }
}
