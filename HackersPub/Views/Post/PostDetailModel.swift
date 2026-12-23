import Observation

/// Loads one post with its thread.
///
/// A response is applied only while its post is still the one on screen and no
/// newer request of the same kind was sent.
@MainActor
@Observable
final class PostDetailModel {
    /// The post the screen was asked for. The content below always belongs to it.
    private(set) var destinationID: String?
    private(set) var post: HackersPub.PostFields?
    private(set) var parent: HackersPub.PostFields?
    private(set) var article: PostDetailPage.Article?
    private(set) var hasMoreReplies = false
    private(set) var isLoadingMoreReplies = false
    /// Set when there is nothing to show.
    private(set) var loadError: UserFacingError?
    /// Set when a refresh failed and the earlier content stays.
    private(set) var refreshError: UserFacingError?
    private(set) var moreRepliesError: UserFacingError?
    private var replies: [HackersPub.PostFields] = []

    @ObservationIgnored private let loader: any PostDetailLoading
    @ObservationIgnored private let store: PostInteractionStore
    @ObservationIgnored private let visibility: PostRowVisibility
    @ObservationIgnored private var hasLoaded = false
    @ObservationIgnored private var repliesCursor: String?
    @ObservationIgnored private var lastPostRequest = 0
    @ObservationIgnored private var lastRepliesRequest = 0
    /// The request that is replacing the list of replies now.
    @ObservationIgnored private var runningRepliesRefresh: Int?
    /// Set when the reader asks for more replies during such a request.
    @ObservationIgnored private var wantsMoreReplies = false
    /// From the parent up. The response with the post has the parent only.
    @ObservationIgnored private lazy var ancestorRows = PagedRows<HackersPub.PostFields>(
        context: .postDetail,
        mergesRefresh: true,
        id: \.id
    ) { [weak self] cursor in
        guard let self else { throw CancellationError() }
        return try await fetchAncestors(after: cursor)
    }

    init(
        loader: any PostDetailLoading = LivePostDetailLoader(),
        store: PostInteractionStore = .shared,
        relationships: ActorRelationshipCoordinator = .shared
    ) {
        self.loader = loader
        self.store = store
        visibility = PostRowVisibility(interactions: store, relationships: relationships)
    }

    var visibleReplies: [HackersPub.PostFields] {
        replies.filter { !visibility.isHidden(PostRowSubject(post: $0)) }
    }

    /// The posts above the parent, with the start of the thread first.
    var ancestors: [HackersPub.PostFields] {
        guard let parent else { return [] }
        return ancestorRows.rows.filter { $0.id != parent.id }.reversed()
    }

    var ancestorLoader: PagedLoader<String> {
        ancestorRows.loader
    }

    var hasMoreAncestors: Bool {
        ancestorLoader.hasLoaded && ancestorLoader.phase != .exhausted && ancestorLoader.phase != .loading(.first)
    }

    /// Whether a post above this one was deleted or its author is blocked.
    func isUnavailable(_ ancestor: HackersPub.PostFields) -> Bool {
        visibility.isHidden(PostRowSubject(post: ancestor))
    }

    func hasReplies(_ reply: HackersPub.PostFields) -> Bool {
        store.entry(showing: reply).replies > 0
    }

    /// Grows when any screen deletes one of the loaded replies.
    var deletedReplyCount: Int {
        replies.count { isDeleted($0.id) }
    }

    /// Whether any screen deleted this post, or the original of this boost.
    var isPostDeleted: Bool {
        post.map { isDeleted($0.interactionID) } ?? false
    }

    var isShowingRefreshError: Bool {
        get { refreshError != nil }
        set { if !newValue { refreshError = nil } }
    }

    /// Shows a post. Nothing of the previous one stays while it loads. Coming
    /// back to a loaded post does not load it again.
    func show(_ postID: String) async {
        if destinationID != postID {
            reset(for: postID)
        }
        if !hasLoaded {
            await load()
        }
    }

    /// Loads the post again. Earlier content stays if that fails.
    func load() async {
        guard let destinationID else { return }
        lastPostRequest += 1
        let request = lastPostRequest
        let repliesRequest = beginRepliesRequest()
        defer { finishRepliesRequest(repliesRequest) }
        loadError = nil
        refreshError = nil

        do {
            let page = try await fetchPage(of: destinationID)
            guard request == lastPostRequest else { return }
            if post?.interactionID != page.post.interactionID {
                setReplies([], next: nil)
            }
            let previousParentID = parent?.id
            post = page.post
            parent = page.parent
            article = page.article
            refreshAncestors(previousParentID: previousParentID)

            if page.post.sharedPost == nil {
                hasLoaded = true
                if repliesRequest == lastRepliesRequest {
                    setReplies(page.replies, next: page.nextRepliesCursor)
                }
            } else {
                // A boost has no thread of its own, so show the original's.
                await refreshReplies()
                if request == lastPostRequest, !Task.isCancelled {
                    hasLoaded = true
                }
            }
        } catch {
            guard request == lastPostRequest, !UserFacingErrorMapper.isCancellation(error) else { return }
            let error = UserFacingErrorMapper.map(error, context: .postDetail)
            if post == nil {
                loadError = error
            } else {
                refreshError = error
            }
        }
    }

    func refreshReplies() async {
        guard let post else { return }
        let request = beginRepliesRequest()
        defer { finishRepliesRequest(request) }
        refreshError = nil
        do {
            let page = try await fetchPage(of: post.interactionID)
            guard request == lastRepliesRequest else { return }
            setReplies(page.replies, next: page.nextRepliesCursor)
        } catch {
            guard request == lastRepliesRequest, !UserFacingErrorMapper.isCancellation(error) else { return }
            refreshError = UserFacingErrorMapper.map(error, context: .postDetail)
        }
    }

    /// Call it when the top of the thread comes on screen.
    func loadAncestors() {
        guard parent != nil else { return }
        if ancestorLoader.hasLoaded {
            ancestorLoader.lastRowAppeared()
        } else if ancestorLoader.phase == .idle {
            Task {
                await ancestorRows.refresh()
            }
        }
    }

    /// Loads the replies if the post has some and none are here, for a reader who
    /// asks to see them.
    func loadRepliesIfMissing() async {
        guard let post, replies.isEmpty,
              store.entry(forID: post.interactionID)?.replies ?? 0 > 0
        else {
            return
        }
        await refreshReplies()
    }

    /// While the list is being replaced, its cursor is about to become useless.
    /// The page is then loaded as soon as that is done.
    func loadMoreReplies() async {
        guard let post, let cursor = repliesCursor, !isLoadingMoreReplies else { return }
        isLoadingMoreReplies = true
        moreRepliesError = nil
        guard runningRepliesRefresh == nil else {
            wantsMoreReplies = true
            return
        }
        let list = lastRepliesRequest
        do {
            let page = try await fetchPage(of: post.interactionID, repliesAfter: cursor)
            // A refresh may have replaced the list this page belongs to.
            guard list == lastRepliesRequest else { return }
            let knownIDs = Set(replies.map(\.id))
            setReplies(
                replies + page.replies.filter { !knownIDs.contains($0.id) },
                next: page.nextRepliesCursor
            )
        } catch {
            guard list == lastRepliesRequest else { return }
            isLoadingMoreReplies = false
            if !UserFacingErrorMapper.isCancellation(error) {
                moreRepliesError = UserFacingErrorMapper.map(error, context: .postDetail)
            }
        }
    }

    /// Updates the counts only, so that the loaded replies stay in place. A
    /// failure is not worth a message.
    func refreshCounts() async {
        guard let post else { return }
        _ = try? await fetchPage(of: post.interactionID)
    }

    func handle(_ event: PostContentEvent) async {
        guard case let .replyCreated(parentPostID, _) = event, parentPostID == post?.interactionID else { return }
        await refreshReplies()
    }

    private func fetchPage(of postID: String, repliesAfter cursor: String? = nil) async throws -> PostDetailPage {
        let generation = store.beginFetch()
        let page = try await loader.page(postID: postID, repliesAfter: cursor)
        for post in [page.post] + [page.parent].compactMap(\.self) + page.replies {
            store.seed(PostInteractionSeed(post: post), generation: generation)
        }
        return page
    }

    private func fetchAncestors(after cursor: String?) async throws -> RowsPage<HackersPub.PostFields> {
        guard let post else { throw CancellationError() }
        let generation = store.beginFetch()
        let page = try await loader.ancestors(ofPost: post.id, after: cursor)
        visibility.seed(page.posts, generation: generation)
        return RowsPage(rows: page.posts, endCursor: page.nextCursor, hasNextPage: page.nextCursor != nil)
    }

    /// Keeps the loaded posts above the parent up to date with the rest.
    private func refreshAncestors(previousParentID: String?) {
        if parent?.id != previousParentID {
            ancestorRows.reset()
        } else if ancestorLoader.hasLoaded {
            Task {
                await ancestorRows.refresh()
            }
        }
    }

    /// Replaces the list that running requests for replies belong to.
    private func beginRepliesRequest() -> Int {
        lastRepliesRequest += 1
        runningRepliesRefresh = lastRepliesRequest
        isLoadingMoreReplies = wantsMoreReplies
        return lastRepliesRequest
    }

    /// Call this however the request ended: after a failure the old list stays,
    /// and so does its cursor.
    private func finishRepliesRequest(_ request: Int) {
        guard request == runningRepliesRefresh else { return }
        runningRepliesRefresh = nil
        guard wantsMoreReplies else { return }
        wantsMoreReplies = false
        isLoadingMoreReplies = false
        // Not part of the refresh, whose task may be cancelled.
        Task.immediate {
            await loadMoreReplies()
        }
    }

    private func setReplies(_ replies: [HackersPub.PostFields], next cursor: String?) {
        self.replies = replies
        repliesCursor = cursor
        hasMoreReplies = cursor != nil
        isLoadingMoreReplies = false
        moreRepliesError = nil
    }

    private func reset(for postID: String) {
        destinationID = postID
        hasLoaded = false
        lastPostRequest += 1
        lastRepliesRequest += 1
        runningRepliesRefresh = nil
        wantsMoreReplies = false
        post = nil
        parent = nil
        article = nil
        ancestorRows.reset()
        loadError = nil
        refreshError = nil
        setReplies([], next: nil)
    }

    private func isDeleted(_ postID: String) -> Bool {
        store.entry(forID: postID)?.isDeleted == true
    }
}
