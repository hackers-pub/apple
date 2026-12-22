@preconcurrency import Apollo
import Foundation

private typealias ActorProfileQueryActor = HackersPub.ActorByHandleQuery.Data.ActorByHandle
private typealias ActorProfilePostNode = HackersPub.PostFields

extension ActorProfileView {
    func loadInitialPosts(
        cachePolicy: CachePolicy.Query.SingleResponse
    ) async {
        guard let request = profilePostsRequestCoordinator.beginInitialLoadIfNeeded() else {
            return
        }

        postsPageState.isLoading = true
        var didLoadInitial = false
        defer {
            if profilePostsRequestCoordinator.finish(
                request,
                didLoadInitial: didLoadInitial
            ) {
                postsPageState.isLoading = false
            }
        }

        do {
            didLoadInitial = try await loadFirstPage(
                cachePolicy: cachePolicy,
                for: request
            )
        } catch is CancellationError {
            return
        } catch {
            guard profilePostsRequestCoordinator.isCurrent(request) else {
                return
            }
            postsPageState.errorMessage = error.localizedDescription
        }
    }

    func refreshProfile() async {
        guard let request = profilePostsRequestCoordinator.beginRefresh() else {
            return
        }

        postsPageState.isLoading = selectedTab == .posts && posts.isEmpty
        let didLoadInitial = await refreshPosts(for: request)
        guard profilePostsRequestCoordinator.finish(
            request,
            didLoadInitial: didLoadInitial
        ) else {
            return
        }

        postsPageState.isLoading = false
        await continueThroughFilteredPosts()
        await refreshSelectedTab()
    }

    /// Fetches older posts while the deletion fence leaves the tab without
    /// rows, because no rendered row exists to trigger load-more.
    func continueThroughFilteredPosts() async {
        await FilteredPageContinuationPolicy.drain(
            needsContinuation: { postsPageState.needsFilteredContinuation(visibleCount: posts.count) },
            cursor: { postsPageState.endCursor },
            loadNext: { await loadMorePosts() }
        )
    }

    /// Fetches older notes while the deletion fence leaves the tab without
    /// rows, because no rendered row exists to trigger load-more.
    func continueThroughFilteredNotes() async {
        await FilteredPageContinuationPolicy.drain(
            needsContinuation: { notesPageState.needsFilteredContinuation(visibleCount: notes.count) },
            cursor: { notesPageState.endCursor },
            loadNext: { await loadMoreNotes() }
        )
    }

    /// Fetches older articles while the deletion fence leaves the tab without
    /// rows, because no rendered row exists to trigger load-more.
    func continueThroughFilteredArticles() async {
        await FilteredPageContinuationPolicy.drain(
            needsContinuation: { articlesPageState.needsFilteredContinuation(visibleCount: articles.count) },
            cursor: { articlesPageState.endCursor },
            loadNext: { await loadMoreArticles() }
        )
    }

    /// Loads the selected tab's first page once, and on every appearance resumes
    /// a filtered continuation that a tab switch or navigation cancelled.
    func loadSelectedTabIfNeeded() async {
        switch selectedTab {
        case .posts:
            await FilteredPageContinuationPolicy.runOnAppearance(
                shouldLoadInitial: !postsPageState.hasLoaded,
                loadInitial: { await loadInitialPosts(cachePolicy: .networkFirst) },
                continueThroughFilteredPages: { await continueThroughFilteredPosts() }
            )
        case .notes:
            await FilteredPageContinuationPolicy.runOnAppearance(
                shouldLoadInitial: !notesPageState.hasLoaded,
                loadInitial: { await loadInitialNotes(cachePolicy: .networkFirst) },
                continueThroughFilteredPages: { await continueThroughFilteredNotes() }
            )
        case .articles:
            await FilteredPageContinuationPolicy.runOnAppearance(
                shouldLoadInitial: !articlesPageState.hasLoaded,
                loadInitial: { await loadInitialArticles(cachePolicy: .networkFirst) },
                continueThroughFilteredPages: { await continueThroughFilteredArticles() }
            )
        }
    }

    func loadMorePosts() async {
        guard let cursor = postsPageState.endCursor,
              postsPageState.hasNextPage,
              let request = profilePostsRequestCoordinator.beginLoadMore()
        else {
            return
        }

        postsPageState.isLoading = true
        defer {
            if profilePostsRequestCoordinator.finish(request, didLoadInitial: false) {
                postsPageState.isLoading = false
            }
        }

        do {
            let generationAtStart = relationshipMutationGeneration
            let response = try await apolloClient.fetch(
                query: HackersPub.ActorByHandleQuery(
                    handle: actorData.handle,
                    after: .some(cursor),
                    before: nil,
                    first: 20,
                    last: nil
                ),
                cachePolicy: .networkOnly
            )
            try Task.checkCancellation()
            guard profilePostsRequestCoordinator.isCurrent(request),
                  let refreshedActor = try actorProfile(from: response, for: request)
            else {
                return
            }

            applyRefreshedActor(refreshedActor, generationAtStart: generationAtStart)
            let appendedCount = appendUniquePosts(
                refreshedActor.posts.edges.map(\.node.fragments.postFields)
            )
            _ = postsPageState.applyLoadMorePage(
                appendedCount: appendedCount,
                nextEndCursor: refreshedActor.posts.pageInfo.endCursor,
                hasNextPage: refreshedActor.posts.pageInfo.hasNextPage
            )
        } catch is CancellationError {
            return
        } catch {
            guard profilePostsRequestCoordinator.isCurrent(request) else {
                return
            }
            postsPageState.errorMessage = error.localizedDescription
        }
    }

    func loadNewerPosts() async {
        guard postsPageState.startCursor != nil,
              let request = profilePostsRequestCoordinator.beginLoadNewer()
        else {
            return
        }

        postsPageState.isLoading = true
        defer {
            if profilePostsRequestCoordinator.finish(request, didLoadInitial: false) {
                postsPageState.isLoading = false
            }
        }

        do {
            try await fetchNewerPosts(for: request)
        } catch is CancellationError {
            return
        } catch {
            guard profilePostsRequestCoordinator.isCurrent(request) else {
                return
            }
            postsPageState.errorMessage = error.localizedDescription
        }
    }

    private func refreshPosts(for request: ActorProfilePostRequest) async -> Bool {
        do {
            if posts.isEmpty || postsPageState.startCursor == nil {
                return try await loadFirstPage(cachePolicy: .networkOnly, for: request)
            }

            try await fetchNewerPosts(for: request)
            return false
        } catch is CancellationError {
            return false
        } catch {
            guard profilePostsRequestCoordinator.isCurrent(request) else {
                return false
            }
            postsPageState.errorMessage = error.localizedDescription
            return false
        }
    }

    private func refreshSelectedTab() async {
        switch selectedTab {
        case .posts:
            break
        case .notes:
            await refreshNotes()
        case .articles:
            await refreshArticles()
        }
    }

    private func loadFirstPage(
        cachePolicy: CachePolicy.Query.SingleResponse,
        for request: ActorProfilePostRequest
    ) async throws -> Bool {
        let generationAtStart = relationshipMutationGeneration
        let response = try await apolloClient.fetch(
            query: HackersPub.ActorByHandleQuery(
                handle: actorData.handle,
                after: nil,
                before: nil,
                first: 20,
                last: nil
            ),
            cachePolicy: cachePolicy
        )
        try Task.checkCancellation()
        guard profilePostsRequestCoordinator.isCurrent(request),
              let refreshedActor = try actorProfile(from: response, for: request)
        else {
            return false
        }

        if response.source == .server {
            applyRefreshedActor(refreshedActor, generationAtStart: generationAtStart)
        } else {
            actorData = refreshedActor
        }
        replacePosts(with: refreshedActor)
        return true
    }

    private func fetchNewerPosts(for request: ActorProfilePostRequest) async throws {
        guard let cursor = postsPageState.startCursor else {
            return
        }
        let generationAtStart = relationshipMutationGeneration
        let response = try await apolloClient.fetch(
            query: HackersPub.ActorByHandleQuery(
                handle: actorData.handle,
                after: nil,
                before: .some(cursor),
                first: nil,
                last: 20
            ),
            cachePolicy: .networkOnly
        )
        try Task.checkCancellation()
        guard profilePostsRequestCoordinator.isCurrent(request),
              let refreshedActor = try actorProfile(from: response, for: request)
        else {
            return
        }

        applyRefreshedActor(refreshedActor, generationAtStart: generationAtStart)
        let previousStartCursor = postsPageState.startCursor
        let prependedCount = prependUniquePosts(refreshedActor.posts.edges.map(\.node.fragments.postFields))
        let nextStartCursor = refreshedActor.posts.pageInfo.startCursor
        postsPageState.hasLoaded = true
        postsPageState.hasPreviousPage = prependedCount > 0 || nextStartCursor != previousStartCursor
            ? refreshedActor.posts.pageInfo.hasPreviousPage
            : false
        if let nextStartCursor {
            postsPageState.startCursor = nextStartCursor
        }
        if postsPageState.endCursor == nil {
            postsPageState.endCursor = refreshedActor.posts.pageInfo.endCursor
        }
        postsPageState.errorMessage = nil
    }

    private func actorProfile(
        from response: GraphQLResponse<HackersPub.ActorByHandleQuery>,
        for request: ActorProfilePostRequest
    ) throws -> ActorProfileQueryActor? {
        if let error = response.errors?.first {
            throw error
        }
        guard let refreshedActor = response.data?.actorByHandle else {
            throw ActorRelationshipServiceError.actorNotFound
        }
        guard refreshedActor.id == request.profileID else {
            return nil
        }
        return refreshedActor
    }

    private func replacePosts(with refreshedActor: ActorProfileQueryActor) {
        posts = filteringDeletedPosts(refreshedActor.posts.edges.map(\.node.fragments.postFields))
        postsPageState.hasLoaded = true
        postsPageState.hasPreviousPage = refreshedActor.posts.pageInfo.hasPreviousPage
        postsPageState.hasNextPage = refreshedActor.posts.pageInfo.hasNextPage
        postsPageState.startCursor = refreshedActor.posts.pageInfo.startCursor
        postsPageState.endCursor = refreshedActor.posts.pageInfo.endCursor
        postsPageState.errorMessage = nil
    }

    @discardableResult
    private func prependUniquePosts(_ incoming: [ActorProfilePostNode]) -> Int {
        let existingIDs = Set(posts.map(\.id))
        let uniquePosts = filteringDeletedPosts(incoming).filter { !existingIDs.contains($0.id) }
        posts = uniquePosts + posts
        return uniquePosts.count
    }

    @discardableResult
    private func appendUniquePosts(_ incoming: [ActorProfilePostNode]) -> Int {
        let existingIDs = Set(posts.map(\.id))
        let uniquePosts = filteringDeletedPosts(incoming).filter { !existingIDs.contains($0.id) }
        posts.append(contentsOf: uniquePosts)
        return uniquePosts.count
    }
}
