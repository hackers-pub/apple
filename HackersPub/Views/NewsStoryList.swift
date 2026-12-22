import SwiftUI

struct NewsStoryList: View {
    @Bindable var feed: NewsFeedController
    /// Opens the composer with a story's link. `nil` for guests.
    let writeNote: ((_ link: String) -> Void)?

    private var loader: PagedLoader<String> {
        feed.stories.loader
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                Picker(NSLocalizedString("news.sort", comment: "News sort picker"), selection: $feed.selectedSort) {
                    ForEach(NewsSortOption.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 12)

                if !feed.stories.rows.isEmpty {
                    stories
                } else if case let .failed(.first, error) = loader.phase {
                    LoadFailureView(message: error.localizedDescription, retry: loader.retry)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                } else if loader.phase == .exhausted {
                    ContentUnavailableView(
                        NSLocalizedString("news.empty.title", comment: "No news stories title"),
                        systemImage: "newspaper",
                        description: Text(NSLocalizedString("news.empty.description", comment: "No news stories description"))
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 48)
                } else {
                    ProgressView(NSLocalizedString("timeline.loading", comment: "Loading indicator"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 48)
                }
            }
            .padding(.top, 8)
            .readableFeedWidth()
        }
        .refreshable {
            await feed.stories.refresh()
        }
    }

    @ViewBuilder
    private var stories: some View {
        if let error = loader.refreshError {
            RefreshErrorBanner(error: error, retry: refresh)
        }

        ForEach(feed.stories.rows, id: \.node.id) { edge in
            VStack(spacing: 0) {
                NewsStoryCardView(
                    story: edge.node,
                    isModerator: feed.moderation.isModerator,
                    writeNote: writeNote.map { writeNote in { writeNote(edge.node.url) } },
                    setPenalty: { setPenalty($0, for: edge.node.uuid) }
                )
                Divider()
            }
        }

        PagingFooter(loader: loader)
    }

    private func refresh() {
        Task {
            await feed.stories.refresh()
        }
    }

    private func setPenalty(_ penalty: HackersPub.NewsPenalty, for storyID: String) {
        Task {
            await feed.setPenalty(penalty, for: storyID)
        }
    }
}
