import Foundation
@testable import HackersPub
import Testing

struct ActorProfilePostRequestCoordinatorTests {
    @Test func sameProfileReappearancePreservesTheLoadedIdentityAndGeneration() {
        var coordinator = ActorProfilePostRequestCoordinator(
            profileID: "actor-a",
            hasLoadedInitial: true
        )
        let generation = coordinator.generation

        let didActivate = coordinator.activate(profileID: "actor-a", hasLoadedInitial: true)
        #expect(!didActivate)
        #expect(coordinator.profileID == "actor-a")
        #expect(coordinator.generation == generation)
        #expect(coordinator.hasLoadedInitial)
    }

    @Test func changingProfileIdentityInvalidatesOldPagesAndRequestsANewInitialLoad() throws {
        var coordinator = ActorProfilePostRequestCoordinator(
            profileID: "actor-a",
            hasLoadedInitial: true
        )
        let optionalOldLoadMore = coordinator.beginLoadMore()
        let oldLoadMore = try #require(optionalOldLoadMore)

        let didActivate = coordinator.activate(profileID: "actor-b", hasLoadedInitial: false)
        #expect(didActivate)
        #expect(!coordinator.isCurrent(oldLoadMore))
        #expect(!coordinator.hasLoadedInitial)

        let optionalInitial = coordinator.beginInitialLoadIfNeeded()
        let initial = try #require(optionalInitial)
        #expect(initial.profileID == "actor-b")
        #expect(initial.kind == .initial)
    }

    @Test func anAuthoritativeRefreshRejectsAnOlderLoadMoreCompletion() throws {
        var coordinator = ActorProfilePostRequestCoordinator(
            profileID: "actor-a",
            hasLoadedInitial: true
        )
        let optionalLoadMore = coordinator.beginLoadMore()
        let loadMore = try #require(optionalLoadMore)
        let optionalRefresh = coordinator.beginRefresh()
        let refresh = try #require(optionalRefresh)

        #expect(!coordinator.isCurrent(loadMore))
        #expect(coordinator.isCurrent(refresh))
        let didFinishStaleLoadMore = coordinator.finish(loadMore, didLoadInitial: false)
        let didFinishRefresh = coordinator.finish(refresh, didLoadInitial: false)
        #expect(!didFinishStaleLoadMore)
        #expect(didFinishRefresh)
    }

    @Test func loadMoreIsSingleFlightAndReopensAfterItsCurrentCompletion() throws {
        var coordinator = ActorProfilePostRequestCoordinator(
            profileID: "actor-a",
            hasLoadedInitial: true
        )
        let optionalFirst = coordinator.beginLoadMore()
        let first = try #require(optionalFirst)

        let secondLoadMore = coordinator.beginLoadMore()
        let loadNewerWhileMoreIsActive = coordinator.beginLoadNewer()
        #expect(secondLoadMore == nil)
        #expect(loadNewerWhileMoreIsActive == nil)
        let didFinishFirst = coordinator.finish(first, didLoadInitial: false)
        #expect(didFinishFirst)

        let optionalNext = coordinator.beginLoadMore()
        let next = try #require(optionalNext)
        #expect(next.generation == first.generation)
        #expect(next != first)
    }

    @Test func aNoProgressLoadMorePageClosesTheCursorToPreventAnInfiniteLoop() {
        var pageState = ActorProfileTabPageState(
            hasLoaded: true,
            isLoading: false,
            hasPreviousPage: false,
            hasNextPage: true,
            startCursor: "newest",
            endCursor: "oldest",
            errorMessage: nil
        )

        let didMakeProgress = pageState.applyLoadMorePage(
            appendedCount: 0,
            nextEndCursor: "oldest",
            hasNextPage: true
        )
        #expect(!didMakeProgress)
        #expect(!pageState.hasNextPage)
        #expect(pageState.endCursor == "oldest")
    }

    @Test func aCursorAdvanceWithoutVisibleRowsStillAllowsTheNextPage() {
        var pageState = ActorProfileTabPageState(
            hasLoaded: true,
            isLoading: false,
            hasPreviousPage: false,
            hasNextPage: true,
            startCursor: "newest",
            endCursor: "oldest",
            errorMessage: nil
        )

        let didMakeProgress = pageState.applyLoadMorePage(
            appendedCount: 0,
            nextEndCursor: "older",
            hasNextPage: true
        )
        #expect(didMakeProgress)
        #expect(pageState.hasNextPage)
        #expect(pageState.endCursor == "older")
    }
}
