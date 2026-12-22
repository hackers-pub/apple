@testable import HackersPub
import Testing

struct TimelineFeedPresentationTests {
    @Test func phaseFollowsTheInitialRequest() {
        var state = TimelineState<Fixture>()
        #expect(TimelineFeedPresentationState(timelineState: state).phase == .empty)

        let initial = state.beginInitial()
        #expect(TimelineFeedPresentationState(timelineState: state).phase == .initialLoading)

        guard let initial else { return }
        _ = state.finish(initial, outcome: .failure("offline"))
        #expect(TimelineFeedPresentationState(timelineState: state).phase == .emptyError("offline"))
    }

    @Test func refreshNewerAndOlderKeepContentAndDirectionalLoadingDistinct() {
        var state = TimelineState<Fixture>()
        guard let initial = state.beginInitial() else { return }
        _ = state.replaceFirstPage(
            [Fixture(id: "old", cursor: "old")],
            pageInfo: pageInfo(),
            identifier: \.id,
            for: initial
        )
        _ = state.finish(initial, outcome: .success)

        guard let refresh = state.beginRefresh() else { return }
        #expect(TimelineFeedPresentationState(timelineState: state).phase == .content)
        _ = state.mergeNewerPage(
            [Fixture(id: "new", cursor: "new")],
            page: TimelineNewerPage(nextCursor: "new", hasMoreNewer: true, fallbackEndCursor: "old"),
            cursor: \.cursor,
            identifier: \.id,
            for: refresh
        )
        _ = state.finish(refresh, outcome: .success)

        let ready = TimelineFeedPresentationState(timelineState: state)
        #expect(ready.showsLoadNewer)
        #expect(!ready.isLoadingNewer)
        #expect(!ready.isLoadingMore)

        guard let newer = state.beginNewer() else { return }
        let loadingNewer = TimelineFeedPresentationState(timelineState: state)
        #expect(loadingNewer.phase == .content)
        #expect(loadingNewer.isLoadingNewer)
        #expect(!loadingNewer.isLoadingMore)
        _ = state.finish(newer, outcome: .success)

        guard state.beginMore() != nil else { return }
        let loadingOlder = TimelineFeedPresentationState(timelineState: state)
        #expect(!loadingOlder.isLoadingNewer)
        #expect(loadingOlder.isLoadingMore)
    }

    @Test func bottomRowVisibilityRetriggersLoadMoreWhenInFlightRequestFinishesWithoutError() {
        var trigger = TimelineLoadMoreTriggerState()

        // Earlier rows appear, then bottom row appears during an in-flight refresh (canLoadMore == false).
        let triggered19 = trigger.rowDidAppear(rowID: "row-19", lastRowID: "row-20", canLoadMore: false, failedRequestKind: nil)
        let triggered20 = trigger.rowDidAppear(rowID: "row-20", lastRowID: "row-20", canLoadMore: false, failedRequestKind: nil)
        #expect(!triggered19)
        #expect(!triggered20)
        #expect(trigger.isBottomRowVisible(lastRowID: "row-20"))

        // An upper row scrolling off screen does not clear bottom visibility.
        trigger.rowDidDisappear(rowID: "row-19")
        #expect(trigger.isBottomRowVisible(lastRowID: "row-20"))

        // Once the in-flight request finishes cleanly, canLoadMore transitions to true and auto-triggers loadMore.
        #expect(
            trigger.shouldAutoTriggerOnCanLoadMoreChange(
                lastRowID: "row-20",
                canLoadMore: true,
                failedRequestKind: nil
            )
        )

        // If new rows were appended, row-20 is no longer the last row so we do not over-fetch.
        #expect(
            !trigger.shouldAutoTriggerOnCanLoadMoreChange(
                lastRowID: "row-40",
                canLoadMore: true,
                failedRequestKind: nil
            )
        )

        // If the bottom row scrolls off screen before canLoadMore becomes true, do not trigger.
        trigger.rowDidDisappear(rowID: "row-20")
        #expect(!trigger.isBottomRowVisible(lastRowID: "row-20"))
        #expect(
            !trigger.shouldAutoTriggerOnCanLoadMoreChange(
                lastRowID: "row-20",
                canLoadMore: true,
                failedRequestKind: nil
            )
        )
    }

    @Test func failedLoadMoreDoesNotAutoLoopOnCanLoadMoreTransitionOrBounce() {
        var trigger = TimelineLoadMoreTriggerState()

        let initialTriggered = trigger.rowDidAppear(rowID: "row-20", lastRowID: "row-20", canLoadMore: true, failedRequestKind: nil)
        #expect(initialTriggered)

        // Failed loadMore sets errorMessage and restores canLoadMore == true; must NOT auto-retrigger.
        #expect(
            !trigger.shouldAutoTriggerOnCanLoadMoreChange(
                lastRowID: "row-20",
                canLoadMore: true,
                failedRequestKind: .older
            )
        )

        // Bouncing the bottom row after an .older failure waits for explicit Retry.
        let triggeredAfterOlderFailure = trigger.rowDidAppear(
            rowID: "row-20",
            lastRowID: "row-20",
            canLoadMore: true,
            failedRequestKind: .older
        )
        #expect(!triggeredAfterOlderFailure)

        // A partial initial load warning still allows scrolling to the bottom to trigger pagination.
        let triggeredAfterInitialPartial = trigger.rowDidAppear(
            rowID: "row-20",
            lastRowID: "row-20",
            canLoadMore: true,
            failedRequestKind: .initial
        )
        #expect(triggeredAfterInitialPartial)
    }

    // F12: an empty feed fetching past a fully filtered first page shows loading, not the empty state.
    @Test func emptyFeedLoadingOlderPageShowsLoadingInsteadOfEmptyState() throws {
        var state = TimelineState<Fixture>()
        let initialToken = state.beginInitial()
        let initial = try #require(initialToken)
        _ = state.replaceFirstPage([], pageInfo: pageInfo(), identifier: \.id, for: initial)
        _ = state.finish(initial, outcome: .success)
        #expect(state.needsFilteredContinuation)

        let olderToken = state.beginMore()
        let older = try #require(olderToken)
        #expect(TimelineFeedPresentationState(timelineState: state).phase == .initialLoading)

        // A stalled continuation is exhausted: the empty state with Retry replaces the error view.
        _ = state.appendPage([], pageInfo: pageInfo(), identifier: \.id, for: older)
        _ = state.finish(older, outcome: .partialSuccess("stalled"))
        #expect(state.isOlderPaginationStalled)
        #expect(!state.needsFilteredContinuation)
        #expect(TimelineFeedPresentationState(timelineState: state).phase == .empty)
    }

    @Test("UX-5b: only a failed older page is reported below the rows", arguments: [
        TimelineRequestKind.refresh, .newer, .older
    ])
    func errorPlacement(kind: TimelineRequestKind) throws {
        var state = TimelineState<Fixture>()
        let begun = state.beginInitial()
        let initial = try #require(begun)
        state.replaceFirstPage(
            [Fixture(id: "a", cursor: "a")],
            pageInfo: TimelinePageInfo(hasPreviousPage: true, hasNextPage: true, startCursor: "a", endCursor: "a"),
            identifier: \.id,
            for: initial
        )
        state.finish(initial, outcome: .success)
        let started = switch kind {
        case .newer: state.beginNewer()
        case .older: state.beginMore()
        case .initial, .refresh: state.beginRefresh()
        }
        try state.finish(#require(started), outcome: .partialSuccess("failed"))

        let presentation = TimelineFeedPresentationState(timelineState: state)
        #expect(presentation.topErrorMessage == (kind == .older ? nil : "failed"))
        #expect(presentation.inlineErrorMessage == (kind == .older ? "failed" : nil))
    }

    private func pageInfo() -> TimelinePageInfo {
        TimelinePageInfo(
            hasPreviousPage: false,
            hasNextPage: true,
            startCursor: "old",
            endCursor: "old"
        )
    }
}

private struct Fixture: Equatable {
    let id: String
    let cursor: String
}
