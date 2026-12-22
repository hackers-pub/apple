@testable import HackersPub
import Testing

@MainActor
struct NotificationFeedStateTests {
    @Test("SOC-4: non-first aggregate overlap upserts every fresh item in server order")
    func stableIdentityUpsertDoesNotDropItemsAfterAReorderedAggregate() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        _ = state.applyLatest(page(
                [fixture("aggregate", "old"), fixture("older-a"), fixture("older-b")],
                end: "old-end",
                hasNext: true
            )
        )

        _ = state.applyLatest(page(
                    [fixture("new-a"), fixture("aggregate", "updated"), fixture("new-b")],
                    end: "fresh-end",
                    hasNext: true
                ))

        #expect(state.items.map(\.id) == ["new-a", "aggregate", "new-b", "older-a", "older-b"])
        let aggregate = state.items.first { $0.id == "aggregate" }
        #expect(aggregate?.payload == "updated")
        #expect(state.pendingGapCursor == "fresh-end")
    }

    @Test("SOC-4: repeated pages and non-progressing cursors close the gap without duplicate identities")
    func repeatedGapPageCannotLoopOrDuplicateRows() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        _ = state.applyLatest(page([fixture("old")], end: "old-end", hasNext: true))
        _ = state.applyLatest(page([fixture("fresh")], end: "fresh-end", hasNext: true))
        let gapRequest = state.beginGapRequest()
        let gap = try #require(gapRequest)

        let acceptedGap = state.finishGap(
            gap,
            with: page([fixture("fresh"), fixture("between"), fixture("between")], end: "fresh-end", hasNext: true)
        )
        #expect(acceptedGap)
        #expect(state.items.map(\.id) == ["fresh", "between", "old"])
        #expect(state.pendingGapCursor == nil)
        #expect(state.beginGapRequest() == nil)
    }

    @Test("FUN-4: refresh connecting to the prefix preserves an unfilled gap with its shifted insertion index")
    func refreshConnectingToPrefixPreservesExistingGapWithShiftedIndex() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        _ = state.applyLatest(page([fixture("old-a"), fixture("old-b")], end: "old-end", hasNext: true))

        _ = state.applyLatest(page([fixture("fresh-a")], end: "gap-1", hasNext: true))
        #expect(state.pendingGapCursor == "gap-1")
        #expect(state.pendingGapInsertionIndex == 1)

        // Second refresh brings one new row and connects to `fresh-a` above the gap.
        _ = state.applyLatest(page([fixture("fresh-b"), fixture("fresh-a")], end: "fresh-b-end", hasNext: true))
        #expect(state.items.map(\.id) == ["fresh-b", "fresh-a", "old-a", "old-b"])
        #expect(state.hasPendingGap)
        #expect(state.pendingGapCursor == "gap-1")
        #expect(state.pendingGapInsertionIndex == 2)

        // A no-op refresh returning the top item must still preserve the gap.
        _ = state.applyLatest(page([fixture("fresh-b")], end: "fresh-b-only", hasNext: true))
        #expect(state.items.map(\.id) == ["fresh-b", "fresh-a", "old-a", "old-b"])
        #expect(state.pendingGapCursor == "gap-1")
        #expect(state.pendingGapInsertionIndex == 2)

        // Filling the preserved gap inserts the missing rows right before `old-a`.
        let gapRequestRaw = state.beginGapRequest()
        let gapRequest = try #require(gapRequestRaw)
        #expect(gapRequest.cursor == "gap-1")
        let accepted = state.finishGap(
            gapRequest,
            with: page([fixture("mid-1"), fixture("old-a")], end: "mid-end", hasNext: true)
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
        _ = state.applyLatest(page([fixture("old-a"), fixture("old-b")], end: "old-end", hasNext: true))

        _ = state.applyLatest(page([fixture("fresh-a")], end: "gap-1", hasNext: true))

        _ = state.applyLatest(page([fixture("fresh-b")], end: "gap-2", hasNext: true))
        #expect(state.items.map(\.id) == ["fresh-b", "fresh-a", "old-a", "old-b"])
        #expect(state.pendingGapCursor == "gap-2")
        #expect(state.pendingGapInsertionIndex == 1)

        // Partial fill of the upper gap advances it and shifts the lower gap.
        let firstGapPartRaw = state.beginGapRequest()
        let firstGapPart = try #require(firstGapPartRaw)
        #expect(firstGapPart.cursor == "gap-2")
        _ = state.finishGap(
            firstGapPart,
            with: page([fixture("mid-b1")], end: "gap-2b", hasNext: true)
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
            with: page([fixture("mid-b2"), fixture("fresh-a")], end: "gap-2c", hasNext: true)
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
            with: page([fixture("mid-a"), fixture("old-a")], end: "gap-1b", hasNext: true)
        )
        #expect(state.items.map(\.id) == ["fresh-b", "mid-b1", "mid-b2", "fresh-a", "mid-a", "old-a", "old-b"])
        #expect(!state.hasPendingGap)
        #expect(state.pendingGapCursor == nil)
        #expect(state.pendingGapInsertionIndex == nil)
    }

    @Test("FUN-4: a bridging refresh closes only gaps bridged by the incoming tail")
    func bridgingRefreshClosesOnlyBridgedGaps() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        _ = state.applyLatest(page([fixture("old-a"), fixture("old-b")], end: "old-end", hasNext: true))

        _ = state.applyLatest(page([fixture("fresh-a")], end: "gap-1", hasNext: true))
        _ = state.applyLatest(page([fixture("fresh-b")], end: "gap-2", hasNext: true))

        // Bridges gap-2 by ending at `fresh-a`, leaving gap-1 intact before `old-a`.
        _ = state.applyLatest(page(
                    [fixture("fresh-c"), fixture("fresh-b"), fixture("mid-b"), fixture("fresh-a")],
                    end: "bridge-top-end",
                    hasNext: true
                ))
        #expect(state.items.map(\.id) == ["fresh-c", "fresh-b", "mid-b", "fresh-a", "old-a", "old-b"])
        #expect(state.hasPendingGap)
        #expect(state.pendingGapCursor == "gap-1")
        #expect(state.pendingGapInsertionIndex == 4)

        // Bridges gap-1 by ending at `old-a`.
        _ = state.applyLatest(page(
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
                ))
        #expect(state.items.map(\.id) == ["fresh-c", "fresh-b", "mid-b", "fresh-a", "mid-a", "old-a", "old-b"])
        #expect(!state.hasPendingGap)
        #expect(state.pendingGapCursor == nil)
        #expect(state.pendingGapInsertionIndex == nil)
    }

    @Test("FUN-4: a gap fill that bridges past lower stacked gaps drops them")
    func gapFillBridgingAcrossMultipleStackedGapsDropsAllBridgedGaps() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        _ = state.applyLatest(page([fixture("old-a"), fixture("old-b")], end: "old-end", hasNext: true))

        _ = state.applyLatest(page([fixture("fresh-a")], end: "gap-1", hasNext: true))
        _ = state.applyLatest(page([fixture("fresh-b")], end: "gap-2", hasNext: true))

        let gapRequestRaw = state.beginGapRequest()
        let gapRequest = try #require(gapRequestRaw)
        #expect(gapRequest.cursor == "gap-2")
        _ = state.finishGap(
            gapRequest,
            with: page(
                    [fixture("mid-b"), fixture("fresh-a"), fixture("mid-a"), fixture("old-a")],
                    end: "bridge-all-end",
                    hasNext: true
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
        _ = state.applyLatest(page([fixture("old-a"), fixture("old-b")], end: "old-end", hasNext: true))

        _ = state.applyLatest(page([fixture("fresh-a")], end: "gap-1", hasNext: true))
        _ = state.applyLatest(page([fixture("fresh-b")], end: "gap-2", hasNext: true))
        #expect(state.hasPendingGap)

        _ = state.applyLatest(page([fixture("only-row")], end: "only-end", hasNext: false))

        #expect(state.items.map(\.id) == ["only-row"])
        #expect(!state.hasPendingGap)
        #expect(state.pendingGapCursor == nil)
        #expect(state.pendingGapInsertionIndex == nil)
    }

    @Test("The first page decides where paging toward older rows goes on")
    func latestPageReportsTheContinuation() {
        var state = NotificationFeedState<Fixture>(id: \.id)
        #expect(state.applyLatest(page([fixture("a"), fixture("b")], end: "b-end", hasNext: true)) == .after("b-end"))
        // Loaded rows stay, so paging continues below them and not below the new page.
        #expect(state.applyLatest(page([fixture("new"), fixture("a")], end: "a-end", hasNext: true)) == .unchanged)
        #expect(state.applyLatest(page([fixture("only")], end: "only-end", hasNext: false)) == .end)
    }

    @Test("An older page updates known rows in place and adds only new ones")
    func olderPageReplacesKnownRowsAndAppendsNewOnes() {
        var state = NotificationFeedState<Fixture>(id: \.id)
        _ = state.applyLatest(page([fixture("a", "old"), fixture("b")], end: "b-end", hasNext: true))
        let inserted = state.appendOlder(
            page([fixture("c"), fixture("a", "updated"), fixture("c")], end: "c-end", hasNext: false)
        )
        #expect(inserted == 1)
        #expect(state.items == [fixture("a", "updated"), fixture("b"), fixture("c")])
    }

    @Test("A newer first page makes a running gap request stale; a failed one keeps its gap")
    func gapRequestLifecycle() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        _ = state.applyLatest(page([fixture("old")], end: "old-end", hasNext: true))
        _ = state.applyLatest(page([fixture("fresh")], end: "gap", hasNext: true))

        let failedRaw = state.beginGapRequest()
        let failed = try #require(failedRaw)
        #expect(state.beginGapRequest() == nil, "Only one gap request runs")
        let acceptedFailure = state.finishGap(failed, with: nil)
        #expect(acceptedFailure)
        #expect(state.pendingGapCursor == "gap")

        let staleRaw = state.beginGapRequest()
        let stale = try #require(staleRaw)
        _ = state.applyLatest(page([fixture("fresh")], end: "gap", hasNext: true))
        #expect(!state.isGapLoading)
        let acceptedStale = state.finishGap(stale, with: page([fixture("late")], end: nil, hasNext: false))
        #expect(!acceptedStale)
        #expect(state.items.map(\.id) == ["fresh", "old"])
    }

    private struct Fixture: Equatable {
        let id: String
        let payload: String
    }

    @Test("FUN-4: a gap page whose tail matches a row above the gap does not close the gap")
    func gapPageTailMatchingRowAboveGapKeepsGapOpen() throws {
        var state = NotificationFeedState<Fixture>(id: \.id)
        _ = state.applyLatest(page([fixture("old-a"), fixture("old-b")], end: "old-end", hasNext: true))

        _ = state.applyLatest(page([fixture("fresh-a")], end: "gap-1", hasNext: true))
        #expect(state.items.map(\.id) == ["fresh-a", "old-a", "old-b"])
        #expect(state.pendingGapCursor == "gap-1")
        #expect(state.pendingGapInsertionIndex == 1)

        let gapRequestRaw = state.beginGapRequest()
        let gapRequest = try #require(gapRequestRaw)
        _ = state.finishGap(
            gapRequest,
            with: page([fixture("mid-a"), fixture("fresh-a")], end: "gap-next", hasNext: true)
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
        hasNext: Bool
    ) -> NotificationFeedPage<Fixture> {
        NotificationFeedPage(
            items: items,
            endCursor: end,
            hasNextPage: hasNext
        )
    }
}
