@testable import HackersPub
import Testing

@MainActor
struct NotificationFeedStateTests {
    @Test("SOC-1: a fresh request is independent from an active gap fill and coalesces one trailing latest request")
    func latestRequestsOutrankGapFillAndCoalesceExactlyOnce() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        state.replaceInitial(with: page([fixture("old-a"), fixture("old-b")], end: "old-end", hasNext: true))

        let firstLatestRequest = state.beginLatestRequest()
        let firstLatest = try #require(firstLatestRequest)
        let firstCompletion = state.finishLatest(
            firstLatest,
            with: .success(page([fixture("fresh-a")], end: "fresh-end", hasNext: true))
        )
        #expect(firstCompletion == nil)
        let gapRequest = state.beginGapRequest()
        let gap = try #require(gapRequest)
        #expect(gap.cursor == "fresh-end")
        #expect(gap.direction == .after)

        let latestRequest = state.beginLatestRequest()
        let latest = try #require(latestRequest)
        let coalescedRequest = state.beginLatestRequest()
        #expect(coalescedRequest == nil) // exactly one trailing request is retained
        let trailingRequest = state.finishLatest(
            latest,
            with: .success(page([fixture("fresh-b")], end: "fresh-b-end", hasNext: true))
        )
        let trailing = try #require(trailingRequest)

        let acceptedStaleGap = state.finishGap(
            gap,
            with: .success(page([fixture("gap-stale")], end: "gap-end", hasNext: false))
        )
        #expect(!acceptedStaleGap)
        #expect(state.items.map(\.id) == ["fresh-b", "fresh-a", "old-a", "old-b"])

        let trailingCompletion = state.finishLatest(
            trailing,
            with: .success(page([fixture("fresh-c")], end: "fresh-c-end", hasNext: true))
        )
        #expect(trailingCompletion == nil)
        #expect(state.items.map(\.id).prefix(3) == ["fresh-c", "fresh-b", "fresh-a"])
        #expect(!state.isLatestLoading)
    }

    @Test("SOC-1: cancellation and errors release the latest slot while retaining exactly one coalesced retry")
    func latestCancellationAndErrorReleaseLoadingAndRemainRetryable() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        state.replaceInitial(with: page([fixture("existing")], end: "end", hasNext: false))

        let cancelledRequest = state.beginLatestRequest()
        let cancelled = try #require(cancelledRequest)
        let coalescedRequest = state.beginLatestRequest()
        #expect(coalescedRequest == nil)
        let queuedRequest = state.finishLatest(cancelled, with: .cancelled)
        let queued = try #require(queuedRequest)
        #expect(state.isLatestLoading)
        #expect(state.errorMessage == nil)

        let failedCompletion = state.finishLatest(queued, with: .failure("offline"))
        #expect(failedCompletion == nil)
        #expect(!state.isLatestLoading)
        #expect(state.errorMessage == "offline")
        let retryRequest = state.beginLatestRequest()
        #expect(retryRequest != nil)
    }

    @Test("SOC-1: a failed gap fill releases its slot and preserves its cursor for retry")
    func failedGapFillIsRetryableWithoutBlockingLatestRequests() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        state.replaceInitial(with: page([fixture("old")], end: "old-end", hasNext: true))
        let latestRequest = state.beginLatestRequest()
        let latest = try #require(latestRequest)
        _ = state.finishLatest(latest, with: .success(page([fixture("fresh")], end: "fresh-end", hasNext: true)))

        let gapRequest = state.beginGapRequest()
        let gap = try #require(gapRequest)
        let acceptedFailure = state.finishGap(gap, with: .failure("offline"))

        #expect(acceptedFailure)
        #expect(!state.isGapLoading)
        #expect(state.pendingGapCursor == "fresh-end")
        let retryGapRequest = state.beginGapRequest()
        #expect(retryGapRequest != nil)
        let concurrentLatestRequest = state.beginLatestRequest()
        #expect(concurrentLatestRequest != nil)
    }

    @Test("SOC-1: an authoritative latest request invalidates older work that was already in flight")
    func latestRequestInvalidatesPreviouslyStartedOlderWork() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        state.replaceInitial(with: page([fixture("old-a"), fixture("old-b")], end: "old-end", hasNext: true))

        let olderRequestValue = state.beginOlderRequest()
        let olderRequest = try #require(olderRequestValue)
        #expect(state.isOlderLoading)

        let latestRequestValue = state.beginLatestRequest()
        let latestRequest = try #require(latestRequestValue)
        #expect(!state.isOlderLoading)
        _ = state.finishLatest(
            latestRequest,
            with: .success(page([fixture("fresh")], end: "fresh-end", hasNext: false))
        )

        let expectedItems = state.items
        let expectedEndCursor = state.endCursor
        let expectedError = state.errorMessage

        let acceptedSuccess = state.finishOlder(
            olderRequest,
            with: .success(page([fixture("stale-success")], end: "stale-end", hasNext: true))
        )
        let acceptedFailure = state.finishOlder(olderRequest, with: .failure("stale-error"))
        let acceptedCancellation = state.finishOlder(olderRequest, with: .cancelled)
        #expect(!acceptedSuccess)
        #expect(!acceptedFailure)
        #expect(!acceptedCancellation)
        #expect(state.items == expectedItems)
        #expect(state.endCursor == expectedEndCursor)
        #expect(state.errorMessage == expectedError)
        #expect(!state.isOlderLoading)
        #expect(!state.hasNextPage)
    }

    @Test("SOC-1: committing an authoritative latest page invalidates older work started during it")
    func latestCommitInvalidatesNewerOverlappingOlderWork() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        state.replaceInitial(with: page([fixture("old")], end: "old-end", hasNext: true))

        let latestRequestValue = state.beginLatestRequest()
        let latestRequest = try #require(latestRequestValue)
        let olderRequestValue = state.beginOlderRequest()
        let olderRequest = try #require(olderRequestValue)
        #expect(state.isOlderLoading)

        _ = state.finishLatest(
            latestRequest,
            with: .success(page([fixture("fresh")], end: "fresh-end", hasNext: false))
        )

        #expect(!state.isOlderLoading)
        let acceptedFailure = state.finishOlder(olderRequest, with: .failure("late older failure"))
        #expect(!acceptedFailure)
        #expect(state.items.map(\.id) == ["fresh"])
        #expect(state.endCursor == "fresh-end")
        #expect(state.errorMessage == nil)
    }

    @Test("SOC-3: both gap completion and older pagination use reachable forward cursors")
    func reachableForwardPaginationUsesCorrectCursorDirection() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        state.replaceInitial(with: page([fixture("old-a")], end: "old-end", hasNext: true))

        let latestRequest = state.beginLatestRequest()
        let latest = try #require(latestRequest)
        _ = state.finishLatest(latest, with: .success(page([fixture("fresh-a")], end: "fresh-end", hasNext: true)))

        let gapRequest = state.beginGapRequest()
        let gap = try #require(gapRequest)
        #expect(gap.kind == .gap)
        #expect(gap.direction == .after)
        #expect(gap.cursor == "fresh-end")

        _ = state.finishGap(gap, with: .success(page([fixture("between")], end: "between-end", hasNext: false)))
        let olderRequest = state.beginOlderRequest()
        let older = try #require(olderRequest)
        #expect(older.kind == .older)
        #expect(older.direction == .after)
        #expect(older.cursor == "old-end")
    }

    @Test("SOC-4: non-first aggregate overlap upserts every fresh item in server order")
    func stableIdentityUpsertDoesNotDropItemsAfterAReorderedAggregate() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        state.replaceInitial(
            with: page(
                [fixture("aggregate", "old"), fixture("older-a"), fixture("older-b")],
                end: "old-end",
                hasNext: true
            )
        )

        let latestRequest = state.beginLatestRequest()
        let latest = try #require(latestRequest)
        _ = state.finishLatest(
            latest,
            with: .success(
                page(
                    [fixture("new-a"), fixture("aggregate", "updated"), fixture("new-b")],
                    end: "fresh-end",
                    hasNext: true
                )
            )
        )

        #expect(state.items.map(\.id) == ["new-a", "aggregate", "new-b", "older-a", "older-b"])
        let aggregate = state.items.first { $0.id == "aggregate" }
        #expect(aggregate?.payload == "updated")
        #expect(state.pendingGapCursor == "fresh-end")
    }

    @Test("SOC-4: repeated pages and non-progressing cursors close the gap without duplicate identities")
    func repeatedGapPageCannotLoopOrDuplicateRows() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        state.replaceInitial(with: page([fixture("old")], end: "old-end", hasNext: true))
        let latestRequest = state.beginLatestRequest()
        let latest = try #require(latestRequest)
        _ = state.finishLatest(latest, with: .success(page([fixture("fresh")], end: "fresh-end", hasNext: true)))
        let gapRequest = state.beginGapRequest()
        let gap = try #require(gapRequest)

        let acceptedGap = state.finishGap(
            gap,
            with: .success(
                page([fixture("fresh"), fixture("between"), fixture("between")], end: "fresh-end", hasNext: true)
            )
        )
        #expect(acceptedGap)
        #expect(state.items.map(\.id) == ["fresh", "between", "old"])
        #expect(state.pendingGapCursor == nil)
        #expect(state.beginGapRequest() == nil)
    }

    @Test("FUN-4: refresh connecting to the prefix preserves an unfilled gap with its shifted insertion index")
    func refreshConnectingToPrefixPreservesExistingGapWithShiftedIndex() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        state.replaceInitial(with: page([fixture("old-a"), fixture("old-b")], end: "old-end", hasNext: true))

        let firstLatestRaw = state.beginLatestRequest()
        let firstLatest = try #require(firstLatestRaw)
        _ = state.finishLatest(
            firstLatest,
            with: .success(page([fixture("fresh-a")], end: "gap-1", hasNext: true))
        )
        #expect(state.pendingGapCursor == "gap-1")
        #expect(state.pendingGapInsertionIndex == 1)

        // Second refresh brings one new row and connects to `fresh-a` above the gap.
        let secondLatestRaw = state.beginLatestRequest()
        let secondLatest = try #require(secondLatestRaw)
        _ = state.finishLatest(
            secondLatest,
            with: .success(page([fixture("fresh-b"), fixture("fresh-a")], end: "fresh-b-end", hasNext: true))
        )
        #expect(state.items.map(\.id) == ["fresh-b", "fresh-a", "old-a", "old-b"])
        #expect(state.hasPendingGap)
        #expect(state.pendingGapCursor == "gap-1")
        #expect(state.pendingGapInsertionIndex == 2)

        // A no-op refresh returning the top item must still preserve the gap.
        let thirdLatestRaw = state.beginLatestRequest()
        let thirdLatest = try #require(thirdLatestRaw)
        _ = state.finishLatest(
            thirdLatest,
            with: .success(page([fixture("fresh-b")], end: "fresh-b-only", hasNext: true))
        )
        #expect(state.items.map(\.id) == ["fresh-b", "fresh-a", "old-a", "old-b"])
        #expect(state.pendingGapCursor == "gap-1")
        #expect(state.pendingGapInsertionIndex == 2)

        // Filling the preserved gap inserts the missing rows right before `old-a`.
        let gapRequestRaw = state.beginGapRequest()
        let gapRequest = try #require(gapRequestRaw)
        #expect(gapRequest.cursor == "gap-1")
        let accepted = state.finishGap(
            gapRequest,
            with: .success(page([fixture("mid-1"), fixture("old-a")], end: "mid-end", hasNext: true))
        )
        #expect(accepted)
        #expect(state.items.map(\.id) == ["fresh-b", "fresh-a", "mid-1", "old-a", "old-b"])
        #expect(!state.hasPendingGap)
        #expect(state.pendingGapCursor == nil)
        #expect(state.pendingGapInsertionIndex == nil)
    }

    @Test("FUN-4: a second disjoint refresh stacks a new gap above the first and fills both in order")
    func secondDisjointRefreshStacksNewGapAboveExistingGapAndFillsInOrder() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        state.replaceInitial(with: page([fixture("old-a"), fixture("old-b")], end: "old-end", hasNext: true))

        let firstLatestRaw = state.beginLatestRequest()
        let firstLatest = try #require(firstLatestRaw)
        _ = state.finishLatest(
            firstLatest,
            with: .success(page([fixture("fresh-a")], end: "gap-1", hasNext: true))
        )

        let secondLatestRaw = state.beginLatestRequest()
        let secondLatest = try #require(secondLatestRaw)
        _ = state.finishLatest(
            secondLatest,
            with: .success(page([fixture("fresh-b")], end: "gap-2", hasNext: true))
        )
        #expect(state.items.map(\.id) == ["fresh-b", "fresh-a", "old-a", "old-b"])
        #expect(state.pendingGapCursor == "gap-2")
        #expect(state.pendingGapInsertionIndex == 1)

        // Partial fill of the upper gap advances it and shifts the lower gap.
        let firstGapPartRaw = state.beginGapRequest()
        let firstGapPart = try #require(firstGapPartRaw)
        #expect(firstGapPart.cursor == "gap-2")
        _ = state.finishGap(
            firstGapPart,
            with: .success(page([fixture("mid-b1")], end: "gap-2b", hasNext: true))
        )
        #expect(state.items.map(\.id) == ["fresh-b", "mid-b1", "fresh-a", "old-a", "old-b"])
        #expect(state.pendingGapCursor == "gap-2b")
        #expect(state.pendingGapInsertionIndex == 2)

        // Closing the upper gap surfaces the preserved lower gap at its shifted index.
        let secondGapPartRaw = state.beginGapRequest()
        let secondGapPart = try #require(secondGapPartRaw)
        #expect(secondGapPart.cursor == "gap-2b")
        _ = state.finishGap(
            secondGapPart,
            with: .success(page([fixture("mid-b2"), fixture("fresh-a")], end: "gap-2c", hasNext: true))
        )
        #expect(state.items.map(\.id) == ["fresh-b", "mid-b1", "mid-b2", "fresh-a", "old-a", "old-b"])
        #expect(state.hasPendingGap)
        #expect(state.pendingGapCursor == "gap-1")
        #expect(state.pendingGapInsertionIndex == 4)

        // Filling the lower gap completes the list.
        let lowerGapRaw = state.beginGapRequest()
        let lowerGap = try #require(lowerGapRaw)
        #expect(lowerGap.cursor == "gap-1")
        _ = state.finishGap(
            lowerGap,
            with: .success(page([fixture("mid-a"), fixture("old-a")], end: "gap-1b", hasNext: true))
        )
        #expect(state.items.map(\.id) == ["fresh-b", "mid-b1", "mid-b2", "fresh-a", "mid-a", "old-a", "old-b"])
        #expect(!state.hasPendingGap)
        #expect(state.pendingGapCursor == nil)
        #expect(state.pendingGapInsertionIndex == nil)
    }

    @Test("FUN-4: a bridging refresh closes only gaps bridged by the incoming tail")
    func bridgingRefreshClosesOnlyBridgedGaps() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        state.replaceInitial(with: page([fixture("old-a"), fixture("old-b")], end: "old-end", hasNext: true))

        let firstLatestRaw = state.beginLatestRequest()
        let firstLatest = try #require(firstLatestRaw)
        _ = state.finishLatest(
            firstLatest,
            with: .success(page([fixture("fresh-a")], end: "gap-1", hasNext: true))
        )
        let secondLatestRaw = state.beginLatestRequest()
        let secondLatest = try #require(secondLatestRaw)
        _ = state.finishLatest(
            secondLatest,
            with: .success(page([fixture("fresh-b")], end: "gap-2", hasNext: true))
        )

        // Bridges gap-2 by ending at `fresh-a`, leaving gap-1 intact before `old-a`.
        let bridgeTopLatestRaw = state.beginLatestRequest()
        let bridgeTopLatest = try #require(bridgeTopLatestRaw)
        _ = state.finishLatest(
            bridgeTopLatest,
            with: .success(
                page(
                    [fixture("fresh-c"), fixture("fresh-b"), fixture("mid-b"), fixture("fresh-a")],
                    end: "bridge-top-end",
                    hasNext: true
                )
            )
        )
        #expect(state.items.map(\.id) == ["fresh-c", "fresh-b", "mid-b", "fresh-a", "old-a", "old-b"])
        #expect(state.hasPendingGap)
        #expect(state.pendingGapCursor == "gap-1")
        #expect(state.pendingGapInsertionIndex == 4)

        // Bridges gap-1 by ending at `old-a`.
        let bridgeBottomLatestRaw = state.beginLatestRequest()
        let bridgeBottomLatest = try #require(bridgeBottomLatestRaw)
        _ = state.finishLatest(
            bridgeBottomLatest,
            with: .success(
                page(
                    [
                        fixture("fresh-c"),
                        fixture("fresh-b"),
                        fixture("mid-b"),
                        fixture("fresh-a"),
                        fixture("mid-a"),
                        fixture("old-a"),
                    ],
                    end: "bridge-bottom-end",
                    hasNext: true
                )
            )
        )
        #expect(state.items.map(\.id) == ["fresh-c", "fresh-b", "mid-b", "fresh-a", "mid-a", "old-a", "old-b"])
        #expect(!state.hasPendingGap)
        #expect(state.pendingGapCursor == nil)
        #expect(state.pendingGapInsertionIndex == nil)
    }

    @Test("FUN-4: a gap fill that bridges past lower stacked gaps drops them")
    func gapFillBridgingAcrossMultipleStackedGapsDropsAllBridgedGaps() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        state.replaceInitial(with: page([fixture("old-a"), fixture("old-b")], end: "old-end", hasNext: true))

        let firstLatestRaw = state.beginLatestRequest()
        let firstLatest = try #require(firstLatestRaw)
        _ = state.finishLatest(
            firstLatest,
            with: .success(page([fixture("fresh-a")], end: "gap-1", hasNext: true))
        )
        let secondLatestRaw = state.beginLatestRequest()
        let secondLatest = try #require(secondLatestRaw)
        _ = state.finishLatest(
            secondLatest,
            with: .success(page([fixture("fresh-b")], end: "gap-2", hasNext: true))
        )

        let gapRequestRaw = state.beginGapRequest()
        let gapRequest = try #require(gapRequestRaw)
        #expect(gapRequest.cursor == "gap-2")
        _ = state.finishGap(
            gapRequest,
            with: .success(
                page(
                    [fixture("mid-b"), fixture("fresh-a"), fixture("mid-a"), fixture("old-a")],
                    end: "bridge-all-end",
                    hasNext: true
                )
            )
        )

        #expect(state.items.map(\.id) == ["fresh-b", "mid-b", "fresh-a", "mid-a", "old-a", "old-b"])
        #expect(!state.hasPendingGap)
        #expect(state.pendingGapCursor == nil)
        #expect(state.pendingGapInsertionIndex == nil)
    }

    @Test("FUN-4: an authoritative single-page refresh clears all stacked pending gaps")
    func authoritativeSinglePageRefreshClearsAllPendingGaps() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        state.replaceInitial(with: page([fixture("old-a"), fixture("old-b")], end: "old-end", hasNext: true))

        let firstLatestRaw = state.beginLatestRequest()
        let firstLatest = try #require(firstLatestRaw)
        _ = state.finishLatest(
            firstLatest,
            with: .success(page([fixture("fresh-a")], end: "gap-1", hasNext: true))
        )
        let secondLatestRaw = state.beginLatestRequest()
        let secondLatest = try #require(secondLatestRaw)
        _ = state.finishLatest(
            secondLatest,
            with: .success(page([fixture("fresh-b")], end: "gap-2", hasNext: true))
        )
        #expect(state.hasPendingGap)

        let authoritativeLatestRaw = state.beginLatestRequest()
        let authoritativeLatest = try #require(authoritativeLatestRaw)
        _ = state.finishLatest(
            authoritativeLatest,
            with: .success(page([fixture("only-row")], end: "only-end", hasNext: false))
        )

        #expect(state.items.map(\.id) == ["only-row"])
        #expect(!state.hasPendingGap)
        #expect(state.pendingGapCursor == nil)
        #expect(state.pendingGapInsertionIndex == nil)
        #expect(!state.hasNextPage)
    }

    private struct Fixture: Equatable {
        let id: String
        let payload: String
    }

    @Test("FUN-4: a gap page whose tail matches a row above the gap does not close the gap")
    func gapPageTailMatchingRowAboveGapKeepsGapOpen() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        state.replaceInitial(with: page([fixture("old-a"), fixture("old-b")], end: "old-end", hasNext: true))

        let latestRaw = state.beginLatestRequest()
        let latest = try #require(latestRaw)
        _ = state.finishLatest(
            latest,
            with: .success(page([fixture("fresh-a")], end: "gap-1", hasNext: true))
        )
        #expect(state.items.map(\.id) == ["fresh-a", "old-a", "old-b"])
        #expect(state.pendingGapCursor == "gap-1")
        #expect(state.pendingGapInsertionIndex == 1)

        let gapRequestRaw = state.beginGapRequest()
        let gapRequest = try #require(gapRequestRaw)
        _ = state.finishGap(
            gapRequest,
            with: .success(
                page([fixture("mid-a"), fixture("fresh-a")], end: "gap-next", hasNext: true)
            )
        )

        #expect(state.items.map(\.id) == ["mid-a", "fresh-a", "old-a", "old-b"])
        #expect(state.hasPendingGap)
        #expect(state.pendingGapCursor == "gap-next")
        #expect(state.pendingGapInsertionIndex == 2)
    }

    private func fixture(_ id: String, _ payload: String? = nil) -> Fixture {
        Fixture(id: id, payload: payload ?? id)
    }

    private func page(
        _ items: [Fixture],
        end: String?,
        hasNext: Bool,
        start: String? = nil
    ) -> NotificationFeedPage<Fixture> {
        NotificationFeedPage(
            items: items,
            startCursor: start,
            endCursor: end,
            hasNextPage: hasNext
        )
    }
}
