import Foundation
@testable import HackersPub
import Testing

struct NewsRequestLifecycleTests {
    @Test func cancellingCurrentInitialRequestReleasesLoadingAndReopensInitialGate() {
        var state = NewsRequestLifecycle()
        let requestID = state.begin()

        #expect(state.isLoading)
        #expect(!state.hasLoadedInitial)

        state.finish(requestID: requestID, outcome: .cancelled)

        #expect(!state.isLoading)
        #expect(state.shouldLoadInitial)
        #expect(state.errorMessage == nil)
    }

    @Test func staleCompletionCannotClearNewerRequestLoading() {
        var state = NewsRequestLifecycle()
        let staleRequestID = state.begin()
        let currentRequestID = state.begin()

        state.finish(requestID: staleRequestID, outcome: .success)

        #expect(state.isLoading)
        #expect(state.currentRequestID == currentRequestID)
        #expect(!state.hasLoadedInitial)

        state.finish(requestID: currentRequestID, outcome: .success)

        #expect(!state.isLoading)
        #expect(state.hasLoadedInitial)
        #expect(!state.shouldLoadInitial)
    }

    @Test func currentFailureReleasesLoadingWithoutClosingInitialGate() {
        var state = NewsRequestLifecycle()
        let requestID = state.begin()

        state.finish(requestID: requestID, outcome: .failure("offline"))

        #expect(!state.isLoading)
        #expect(!state.hasLoadedInitial)
        #expect(state.shouldLoadInitial)
        #expect(state.errorMessage == "offline")
    }
}

struct NewsAdminLoadStateTests {
    @Test func initialFailureRecordsAttemptWithoutMarkingAdminStateLoaded() {
        var state = NewsAdminLoadState()
        let requestID = state.begin()

        state.finish(requestID: requestID, outcome: .failure("offline"))

        #expect(state.hasAttemptedInitialLoad)
        #expect(!state.hasLoadedInitial)
        #expect(!state.isLoading)
        #expect(state.showsInitialFailure)
        #expect(state.initialErrorMessage == "offline")
    }

    @Test func actionFailureAfterInitialSuccessPreservesLoadedAdminState() {
        var state = NewsAdminLoadState()
        let initialRequestID = state.begin()
        state.finish(requestID: initialRequestID, outcome: .success)

        state.recordActionFailure("could not recompute")

        #expect(state.hasAttemptedInitialLoad)
        #expect(state.hasLoadedInitial)
        #expect(!state.showsInitialFailure)
        #expect(state.actionErrorMessage == "could not recompute")
    }
}

struct NewsModerationPresentationStateTests {
    @Test func authorizationFailureRemovesModeratorAffordances() throws {
        var state = NewsModerationPresentationState(isModerator: true)

        state.record(.notAuthorized)

        #expect(state.error == .notAuthorized)
        #expect(!state.isModerator)
        #expect(try !#require(state.error?.canRetry))
    }

    @Test func authenticationFailureAlsoRemovesModeratorAffordances() throws {
        var state = NewsModerationPresentationState(isModerator: true)

        state.record(.notAuthenticated)

        #expect(state.error == .notAuthenticated)
        #expect(!state.isModerator)
        #expect(try !#require(state.error?.canRetry))
    }

    @Test func transientResponseFailureKeepsModeratorAffordancesAndCanRetry() throws {
        var state = NewsModerationPresentationState(isModerator: true)

        state.record(.graphQLError("server unavailable"))

        #expect(state.error == .graphQLError("server unavailable"))
        #expect(state.isModerator)
        #expect(try #require(state.error?.canRetry))
    }

    @Test func missingMutationResultStaysRetryableWithoutChangingModeratorStatus() throws {
        var state = NewsModerationPresentationState(isModerator: true)

        state.record(.missingResult)

        #expect(state.error == .missingResult)
        #expect(state.isModerator)
        #expect(try #require(state.error?.canRetry))
    }
}

struct NewsFeedStateTests {
    private struct TestEdge: Equatable {
        let id: String
    }

    @Test func failedRefreshPreservesExistingEdgesAndPaginationCursor() {
        var state = NewsFeedState<NewsSortOption, TestEdge>(selectedSort: .popular)
        let initialToken = state.beginRefresh()
        let committed = state.applyRefreshSuccess(
            initialToken,
            edges: [TestEdge(id: "story-1")],
            hasNextPage: true,
            endCursor: "cursor-1"
        )
        #expect(committed)

        let refreshToken = state.beginRefresh()
        state.finishFailure(refreshToken, message: "offline")

        #expect(state.edges == [TestEdge(id: "story-1")])
        #expect(state.hasNextPage)
        #expect(state.endCursor == "cursor-1")
        #expect(state.loadedSort == .popular)
        #expect(state.errorMessage == "offline")
        #expect(state.failedRequestKind == .refresh)
        #expect(state.retryRequestKind == .refresh)
    }

    @Test func cancelledRefreshPreservesExistingEdgesAndPaginationCursor() {
        var state = NewsFeedState<NewsSortOption, TestEdge>(selectedSort: .popular)
        let initialToken = state.beginRefresh()
        state.applyRefreshSuccess(
            initialToken,
            edges: [TestEdge(id: "story-1")],
            hasNextPage: true,
            endCursor: "cursor-1"
        )

        let refreshToken = state.beginRefresh()
        state.finishCancelled(refreshToken)

        #expect(state.edges == [TestEdge(id: "story-1")])
        #expect(state.hasNextPage)
        #expect(state.endCursor == "cursor-1")
        #expect(state.loadedSort == .popular)
        #expect(state.errorMessage == nil)
        #expect(state.failedRequestKind == nil)
    }

    @Test func sortSwitchIsolatesCursorsAndRejectsStaleCrossSortCommits() {
        var state = NewsFeedState<NewsSortOption, TestEdge>(selectedSort: .popular)
        let popularToken = state.beginRefresh()
        state.applyRefreshSuccess(
            popularToken,
            edges: [TestEdge(id: "popular-1")],
            hasNextPage: true,
            endCursor: "popular-cursor"
        )
        let staleLoadMoreToken = state.beginLoadMore()
        #expect(staleLoadMoreToken?.cursor == "popular-cursor")
        #expect(staleLoadMoreToken?.requestedSort == .popular)

        state.selectedSort = .newest
        state.resetForSortChange()

        #expect(state.edges.isEmpty)
        #expect(state.endCursor == nil)
        #expect(!state.hasNextPage)
        #expect(state.loadedSort == nil)
        #expect(!state.canLoadMore)
        #expect(state.beginLoadMore() == nil)

        if let staleLoadMoreToken {
            let applied = state.applyLoadMoreSuccess(
                staleLoadMoreToken,
                edges: [TestEdge(id: "popular-2")],
                edgeID: \.id,
                hasNextPage: true,
                endCursor: "popular-cursor-2"
            )
            #expect(!applied)
        }

        let newestToken = state.beginRefresh()
        #expect(newestToken.requestedSort == .newest)
        #expect(state.edges.isEmpty)
        #expect(state.endCursor == nil)
        #expect(state.loadedSort == nil)

        let committedNewest = state.applyRefreshSuccess(
            newestToken,
            edges: [TestEdge(id: "newest-1")],
            hasNextPage: false,
            endCursor: nil
        )
        #expect(committedNewest)
        #expect(state.edges == [TestEdge(id: "newest-1")])
        #expect(state.loadedSort == .newest)
    }

    @Test func loadMoreFailurePreservesCursorAndTargetsLoadMoreOnRetry() {
        var state = NewsFeedState<NewsSortOption, TestEdge>(selectedSort: .popular)
        let initialToken = state.beginRefresh()
        state.applyRefreshSuccess(
            initialToken,
            edges: [TestEdge(id: "story-1")],
            hasNextPage: true,
            endCursor: "cursor-1"
        )

        let loadMoreToken = state.beginLoadMore()
        #expect(loadMoreToken?.cursor == "cursor-1")

        if let loadMoreToken {
            state.finishFailure(loadMoreToken, message: "network lost")
        }

        #expect(state.edges == [TestEdge(id: "story-1")])
        #expect(state.hasNextPage)
        #expect(state.endCursor == "cursor-1")
        #expect(state.errorMessage == "network lost")
        #expect(state.failedRequestKind == .loadMore)
        #expect(state.retryRequestKind == .loadMore)
    }

    @Test func cancellationHelperMatchesCancellationErrorAndURLErrorCancelled() {
        #expect(isNewsRequestCancellation(CancellationError()))
        #expect(isNewsRequestCancellation(URLError(.cancelled)))
        #expect(!isNewsRequestCancellation(URLError(.notConnectedToInternet)))
    }
}

struct NewsStoryDetailStateTests {
    private struct TestStory: Equatable {
        let id: String
    }

    private struct TestDiscussionEdge: Equatable {
        let rowID: String
        let postID: String
        let displayedPostID: String?

        var identity: PostListItemIdentity {
            PostListItemIdentity(rowID: rowID, postID: postID, displayedPostID: displayedPostID)
        }
    }

    @Test func graphQLErrorOnInitialLoadFailsWithoutShowingNotFound() {
        var state = NewsStoryDetailState<TestStory, TestDiscussionEdge>()
        let token = state.beginRefresh()

        state.applyRefreshResponse(
            token,
            graphQLErrorMessage: "internal error",
            data: NewsStoryDetailPayload(story: nil, sharingPosts: [], hasNextPage: false, endCursor: nil),
            identity: \.identity
        )

        #expect(state.story == nil)
        #expect(state.errorMessage == "internal error")
        #expect(!state.showsNotFound)
        #expect(state.failedRequestKind == .refresh)
        #expect(state.retryRequestKind == .refresh)
    }

    @Test func nilDataWithEmptyErrorsFailsWithUnknownErrorWithoutShowingNotFound() {
        var state = NewsStoryDetailState<TestStory, TestDiscussionEdge>()
        let token = state.beginRefresh()

        state.applyRefreshResponse(
            token,
            graphQLErrorMessage: nil,
            data: nil,
            identity: \.identity,
            unknownErrorMessage: "Unknown error"
        )

        #expect(state.story == nil)
        #expect(state.errorMessage == "Unknown error")
        #expect(!state.showsNotFound)
        #expect(state.failedRequestKind == .refresh)
    }

    @Test func emptyErrorsAndNonNilDataWithNilStoryShowsNotFound() {
        var state = NewsStoryDetailState<TestStory, TestDiscussionEdge>()
        let token = state.beginRefresh()

        state.applyRefreshResponse(
            token,
            graphQLErrorMessage: nil,
            data: NewsStoryDetailPayload(story: nil, sharingPosts: [], hasNextPage: false, endCursor: nil),
            identity: \.identity
        )

        #expect(state.story == nil)
        #expect(state.errorMessage == nil)
        #expect(state.showsNotFound)
    }

    @Test func refreshGraphQLErrorAndCancellationPreserveStoryAndPagination() {
        var state = NewsStoryDetailState<TestStory, TestDiscussionEdge>()
        let initialToken = state.beginRefresh()
        let initialEdge = TestDiscussionEdge(rowID: "post-1", postID: "post-1", displayedPostID: nil)
        state.applyRefreshResponse(
            initialToken,
            graphQLErrorMessage: nil,
            data: NewsStoryDetailPayload(
                story: TestStory(id: "story-1"),
                sharingPosts: [initialEdge],
                hasNextPage: true,
                endCursor: "page-1"
            ),
            identity: \.identity
        )

        let errorRefreshToken = state.beginRefresh()
        state.applyRefreshResponse(
            errorRefreshToken,
            graphQLErrorMessage: "upstream failure",
            data: nil,
            identity: \.identity
        )

        #expect(state.story == TestStory(id: "story-1"))
        #expect(state.sharingPosts == [initialEdge])
        #expect(state.hasNextPage)
        #expect(state.endCursor == "page-1")
        #expect(state.errorMessage == "upstream failure")
        #expect(state.failedRequestKind == .refresh)

        let cancelledRefreshToken = state.beginRefresh()
        state.finishCancelled(cancelledRefreshToken)

        #expect(state.story == TestStory(id: "story-1"))
        #expect(state.sharingPosts == [initialEdge])
        #expect(state.hasNextPage)
        #expect(state.endCursor == "page-1")
        #expect(state.errorMessage == nil)
        #expect(state.failedRequestKind == nil)
    }

    @Test func loadMoreGraphQLErrorPreservesPaginationAndTargetsLoadMoreOnRetry() {
        var state = NewsStoryDetailState<TestStory, TestDiscussionEdge>()
        let initialToken = state.beginRefresh()
        let initialEdge = TestDiscussionEdge(rowID: "post-1", postID: "post-1", displayedPostID: nil)
        state.applyRefreshResponse(
            initialToken,
            graphQLErrorMessage: nil,
            data: NewsStoryDetailPayload(
                story: TestStory(id: "story-1"),
                sharingPosts: [initialEdge],
                hasNextPage: true,
                endCursor: "page-1"
            ),
            identity: \.identity
        )

        let loadMoreToken = state.beginLoadMore()
        #expect(loadMoreToken?.cursor == "page-1")

        if let loadMoreToken {
            state.applyLoadMoreResponse(
                loadMoreToken,
                graphQLErrorMessage: "pagination failed",
                hasData: true,
                page: nil,
                edgeID: \.rowID,
                identity: \.identity
            )
        }

        #expect(state.story == TestStory(id: "story-1"))
        #expect(state.sharingPosts == [initialEdge])
        #expect(state.hasNextPage)
        #expect(state.endCursor == "page-1")
        #expect(state.errorMessage == "pagination failed")
        #expect(state.failedRequestKind == .loadMore)
        #expect(state.retryRequestKind == .loadMore)
    }

    @Test func deletedPostIDsFenceFiltersCurrentAndLateRefreshAndLoadMoreResponses() {
        var state = NewsStoryDetailState<TestStory, TestDiscussionEdge>()
        let refreshToken = state.beginRefresh()

        // Delete posts before they are even present in sharingPosts (e.g., while refresh is in flight).
        state.applyPostContentEvent(.postDeleted(postID: "post-2"), identity: \.identity)
        state.applyPostContentEvent(.postDeleted(postID: "orig-3"), identity: \.identity)

        #expect(state.deletedPostIDs == ["post-2", "orig-3"])

        let post1 = TestDiscussionEdge(rowID: "post-1", postID: "post-1", displayedPostID: nil)
        let post2 = TestDiscussionEdge(rowID: "post-2", postID: "post-2", displayedPostID: nil)
        let shared3 = TestDiscussionEdge(rowID: "wrapper-3", postID: "wrapper-3", displayedPostID: "orig-3")
        let post4 = TestDiscussionEdge(rowID: "post-4", postID: "post-4", displayedPostID: nil)

        state.applyRefreshResponse(
            refreshToken,
            graphQLErrorMessage: nil,
            data: NewsStoryDetailPayload(
                story: TestStory(id: "story-1"),
                sharingPosts: [post1, post2, shared3],
                hasNextPage: true,
                endCursor: "page-1"
            ),
            identity: \.identity
        )

        #expect(state.sharingPosts == [post1])

        let loadMoreToken = state.beginLoadMore()
        #expect(loadMoreToken != nil)

        // Delete a currently visible post while loadMore is in flight.
        state.applyPostContentEvent(.postDeleted(postID: "post-1"), identity: \.identity)
        #expect(state.sharingPosts.isEmpty)

        if let loadMoreToken {
            state.applyLoadMoreResponse(
                loadMoreToken,
                graphQLErrorMessage: nil,
                hasData: true,
                page: NewsStoryDiscussionPage(
                    edges: [post2, shared3, post4],
                    hasNextPage: false,
                    endCursor: nil
                ),
                edgeID: \.rowID,
                identity: \.identity
            )
        }

        #expect(state.sharingPosts == [post4])
    }
}

extension NewsStoryDetailStateTests {
    private func loadedState(
        sharingPosts: [TestDiscussionEdge],
        deleted: [String],
        hasNextPage: Bool,
        endCursor: String?
    ) -> NewsStoryDetailState<TestStory, TestDiscussionEdge> {
        var state = NewsStoryDetailState<TestStory, TestDiscussionEdge>()
        for postID in deleted {
            state.applyPostContentEvent(.postDeleted(postID: postID), identity: \.identity)
        }
        let token = state.beginRefresh()
        state.applyRefreshResponse(
            token,
            graphQLErrorMessage: nil,
            data: NewsStoryDetailPayload(
                story: TestStory(id: "story-1"),
                sharingPosts: sharingPosts,
                hasNextPage: hasNextPage,
                endCursor: endCursor
            ),
            identity: \.identity
        )
        return state
    }

    private func edge(_ id: String) -> TestDiscussionEdge {
        TestDiscussionEdge(rowID: id, postID: id, displayedPostID: nil)
    }

    // F12: a fully filtered discussion page with a next cursor continues instead of showing empty.
    @Test @MainActor func fullyFilteredDiscussionPageContinuesToNextPage() async {
        var state = loadedState(sharingPosts: [edge("gone")], deleted: ["gone"], hasNextPage: true, endCursor: "page-1")
        #expect(state.sharingPosts.isEmpty)
        #expect(state.needsFilteredContinuation)

        var requestedCursors: [String] = []
        let loads = await FilteredPageContinuationPolicy.drain(
            needsContinuation: { state.needsFilteredContinuation },
            cursor: { state.endCursor },
            loadNext: {
                guard let token = state.beginLoadMore(), let cursor = token.cursor else { return }
                requestedCursors.append(cursor)
                state.applyLoadMoreResponse(
                    token,
                    graphQLErrorMessage: nil,
                    hasData: true,
                    page: NewsStoryDiscussionPage(edges: [edge("kept")], hasNextPage: true, endCursor: "page-2"),
                    edgeID: \.rowID,
                    identity: \.identity
                )
            }
        )

        #expect(loads == 1)
        #expect(requestedCursors == ["page-1"])
        #expect(state.sharingPosts == [edge("kept")])
        #expect(!state.needsFilteredContinuation)
    }

    // F12: a page that neither adds rows nor advances ends the continuation so the empty state can show.
    @Test @MainActor func filteredDiscussionContinuationStopsWithoutProgress() async {
        var state = loadedState(sharingPosts: [edge("gone")], deleted: ["gone"], hasNextPage: true, endCursor: "page-1")

        var requestedCursors: [String] = []
        let loads = await FilteredPageContinuationPolicy.drain(
            needsContinuation: { state.needsFilteredContinuation },
            cursor: { state.endCursor },
            loadNext: {
                guard let token = state.beginLoadMore(), let cursor = token.cursor else { return }
                requestedCursors.append(cursor)
                state.applyLoadMoreResponse(
                    token,
                    graphQLErrorMessage: nil,
                    hasData: true,
                    page: NewsStoryDiscussionPage(edges: [edge("gone")], hasNextPage: true, endCursor: "page-1"),
                    edgeID: \.rowID,
                    identity: \.identity
                )
            }
        )

        #expect(loads == 1)
        #expect(requestedCursors == ["page-1"])
        #expect(state.sharingPosts.isEmpty)
        #expect(!state.hasNextPage)
        #expect(!state.canLoadMore)
        #expect(!state.needsFilteredContinuation)
    }

    // R4: a discussion continuation cancelled by navigation resumes on the next
    // appearance although the initial fetch succeeded and is not repeated.
    @Test @MainActor func cancelledFilteredDiscussionContinuationResumesOnAppearance() async throws {
        var state = loadedState(
            sharingPosts: [edge("gone")],
            deleted: ["gone"],
            hasNextPage: true,
            endCursor: "page-1"
        )
        let cancelledToken = state.beginLoadMore()
        let cancelled = try #require(cancelledToken)
        state.finishCancelled(cancelled)
        #expect(!state.shouldLoadInitial)
        #expect(state.sharingPosts.isEmpty)
        #expect(state.needsFilteredContinuation)

        var initialLoads = 0
        var requestedCursors: [String] = []
        await FilteredPageContinuationPolicy.runOnAppearance(
            shouldLoadInitial: state.shouldLoadInitial,
            loadInitial: { initialLoads += 1 },
            continueThroughFilteredPages: {
                await FilteredPageContinuationPolicy.drain(
                    needsContinuation: { state.needsFilteredContinuation },
                    cursor: { state.endCursor },
                    loadNext: {
                        guard let token = state.beginLoadMore(), let cursor = token.cursor else { return }
                        requestedCursors.append(cursor)
                        state.applyLoadMoreResponse(
                            token,
                            graphQLErrorMessage: nil,
                            hasData: true,
                            page: NewsStoryDiscussionPage(
                                edges: [edge("kept")],
                                hasNextPage: false,
                                endCursor: "page-2"
                            ),
                            edgeID: \.rowID,
                            identity: \.identity
                        )
                    }
                )
            }
        )

        #expect(initialLoads == 0)
        #expect(requestedCursors == ["page-1"])
        #expect(state.sharingPosts == [edge("kept")])
    }

    // R4: the detail view gates only the initial fetch, not the continuation, on appearance.
    @Test func newsDetailAppearanceRunsTheContinuationOutsideTheInitialGate() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(
            contentsOf: root.appending(path: "HackersPub/Views/NewsView.swift"),
            encoding: .utf8
        )

        #expect(!source.contains("guard detailState.shouldLoadInitial else { return }"))
        #expect(source.contains("shouldLoadInitial: detailState.shouldLoadInitial,"))
        #expect(source.contains("{ await continueThroughFilteredDiscussion() }"))
    }
}

struct NewsExternalURLPolicyTests {
    @Test func allowsHTTPAndHTTPSAndRejectsUnsafeSchemes() {
        #expect(NewsExternalURLPolicy.allowedURL(from: "https://hackers.pub/news")?.absoluteString == "https://hackers.pub/news")
        #expect(NewsExternalURLPolicy.allowedURL(from: "http://example.com/article")?.absoluteString == "http://example.com/article")
        #expect(NewsExternalURLPolicy.allowedURL(from: "javascript:alert(1)") == nil)
        #expect(NewsExternalURLPolicy.allowedURL(from: "file:///etc/passwd") == nil)
        #expect(NewsExternalURLPolicy.allowedURL(from: "tel:+1234567890") == nil)
        #expect(NewsExternalURLPolicy.allowedURL(from: "https:///missing-host") == nil)
    }
}
