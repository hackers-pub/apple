import Apollo
import Foundation
import Observation

typealias NewsStoryEdge = HackersPub.NewsStoriesQuery.Data.NewsStories.Edge
typealias NewsStoryDetail = HackersPub.NewsStoryDetailQuery.Data.NewsStory

/// The news list in one sort order at a time.
@MainActor
@Observable
final class NewsFeedController {
    var selectedSort = NewsSortOption.popular {
        didSet {
            if selectedSort != oldValue {
                stories.reset()
            }
        }
    }

    var moderation = NewsModerationPresentationState()
    @ObservationIgnored private var lastPenalty: (penalty: HackersPub.NewsPenalty, storyID: String)?
    @ObservationIgnored private let client: ApolloClient
    @ObservationIgnored private(set) lazy var stories = PagedRows<NewsStoryEdge>(
        context: .news,
        // Stories are ranked, so an old tail cannot follow a new first page.
        mergesRefresh: false,
        id: \.node.id
    ) { [weak self] cursor in
        guard let self else { throw CancellationError() }
        return try await fetch(after: cursor)
    }

    init(client: ApolloClient = apolloClient) {
        self.client = client
    }

    func setPenalty(_ penalty: HackersPub.NewsPenalty, for storyID: String) async {
        lastPenalty = (penalty, storyID)
        moderation.clearError()
        do {
            let mutation = HackersPub.SetNewsScorePenaltyMutation(id: storyID, penalty: .case(penalty))
            let result = try await client.payload(of: mutation).setNewsScorePenalty
            if result?.asPostLink != nil {
                await stories.refresh()
            } else if result?.asNotAuthenticatedError != nil {
                moderation.record(.notAuthenticated)
            } else if result?.asNotAuthorizedError != nil {
                moderation.record(.notAuthorized)
            } else {
                moderation.record(.missingResult)
            }
        } catch where UserFacingErrorMapper.isCancellation(error) {
            // Nobody is left to read about it.
        } catch {
            moderation.record(.request(UserFacingErrorMapper.map(error, context: .news)))
        }
    }

    func retryPenalty() async {
        guard let lastPenalty else { return }
        await setPenalty(lastPenalty.penalty, for: lastPenalty.storyID)
    }

    private func fetch(after cursor: String?) async throws -> RowsPage<NewsStoryEdge> {
        let data = try await client.data(
            of: HackersPub.NewsStoriesQuery(
                order: .some(selectedSort.order),
                after: cursor.map { .some($0) } ?? nil,
                first: 25
            ),
            cachePolicy: .networkOnly
        )
        let pageInfo = data.newsStories.pageInfo
        return RowsPage(
            rows: data.newsStories.edges,
            endCursor: pageInfo.endCursor,
            hasNextPage: pageInfo.hasNextPage
        ) { [weak self] in
            guard let self else { return }
            moderation.updateModeratorStatus(data.viewer?.moderator ?? (cursor != nil && moderation.isModerator))
        }
    }
}

/// One news story and the posts that share it.
@MainActor
@Observable
final class NewsStoryDetailController {
    private(set) var story: NewsStoryDetail?
    @ObservationIgnored let visibility: PostRowVisibility
    @ObservationIgnored private let storyID: String
    @ObservationIgnored private let client: ApolloClient
    @ObservationIgnored private(set) lazy var discussion = PagedRows<HackersPub.PostFields>(
        context: .news,
        mergesRefresh: false,
        id: \.id
    ) { [weak self] cursor in
        guard let self else { throw CancellationError() }
        return try await fetch(after: cursor)
    }

    init(
        storyID: String,
        client: ApolloClient = apolloClient,
        visibility: PostRowVisibility = PostRowVisibility()
    ) {
        self.storyID = storyID
        self.client = client
        self.visibility = visibility
    }

    /// The server answered and knows no such story.
    var isNotFound: Bool {
        discussion.loader.hasLoaded && story == nil
    }

    var visiblePosts: [HackersPub.PostFields] {
        discussion.rows.filter { !visibility.isHidden(PostRowSubject(post: $0)) }
    }

    private func fetch(after cursor: String?) async throws -> RowsPage<HackersPub.PostFields> {
        let generation = visibility.interactions.beginFetch()
        let story = try await client.data(
            of: HackersPub.NewsStoryDetailQuery(
                id: storyID,
                after: cursor.map { .some($0) } ?? nil,
                first: 20
            ),
            cachePolicy: .networkOnly
        ).newsStory
        let posts = story?.sharingPosts.edges.map(\.node.fragments.postFields) ?? []
        visibility.seed(posts, generation: generation)
        return RowsPage(
            rows: posts,
            endCursor: story?.sharingPosts.pageInfo.endCursor,
            hasNextPage: story?.sharingPosts.pageInfo.hasNextPage ?? false
        ) { [weak self] in
            if cursor == nil {
                self?.story = story
            }
        }
    }
}
