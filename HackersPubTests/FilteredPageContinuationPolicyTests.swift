import Foundation
@testable import HackersPub
import Testing

@MainActor
struct FilteredPageContinuationPolicyTests {
    @Test func progressRequiresInsertedRowsOrAnUnseenCursor() {
        #expect(FilteredPageContinuationPolicy.madeProgress(previousCursor: "a", nextCursor: "a", insertedCount: 1))
        #expect(FilteredPageContinuationPolicy.madeProgress(previousCursor: "a", nextCursor: "b", insertedCount: 0))
        #expect(!FilteredPageContinuationPolicy.madeProgress(previousCursor: "a", nextCursor: "a", insertedCount: 0))
        #expect(!FilteredPageContinuationPolicy.madeProgress(previousCursor: "a", nextCursor: nil, insertedCount: 0))
        #expect(
            !FilteredPageContinuationPolicy.madeProgress(
                previousCursor: "b",
                nextCursor: "a",
                insertedCount: 0,
                visitedCursors: ["a"]
            )
        )
    }

    @Test func drainStopsWhenALoadLeavesTheCursorUnchanged() async {
        var loads = 0
        let count = await FilteredPageContinuationPolicy.drain(
            needsContinuation: { true },
            cursor: { "same" },
            loadNext: { loads += 1 }
        )
        #expect(count == 1)
        #expect(loads == 1)
    }

    @Test func drainStopsWhenTheCursorCyclesBackToARequestedCursor() async {
        let cycle = ["a": "b", "b": "a"]
        var cursor = "a"
        var requested: [String] = []
        let count = await FilteredPageContinuationPolicy.drain(
            needsContinuation: { true },
            cursor: { cursor },
            loadNext: {
                requested.append(cursor)
                cursor = cycle[cursor] ?? cursor
            }
        )
        #expect(count == 2)
        #expect(requested == ["a", "b"])
    }

    @Test func drainDoesNothingWithoutAContinuation() async {
        var loads = 0
        let withoutNeed = await FilteredPageContinuationPolicy.drain(
            needsContinuation: { false },
            cursor: { "a" },
            loadNext: { loads += 1 }
        )
        let withoutCursor = await FilteredPageContinuationPolicy.drain(
            needsContinuation: { true },
            cursor: { nil },
            loadNext: { loads += 1 }
        )
        #expect(withoutNeed == 0)
        #expect(withoutCursor == 0)
        #expect(loads == 0)
    }

    @Test func drainStopsWhenItsTaskIsCancelled() async {
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            var next = 0
            return await FilteredPageContinuationPolicy.drain(
                needsContinuation: { true },
                cursor: { String(next) },
                loadNext: { next += 1 }
            )
        }
        #expect(await task.value == 0)
    }

    // R4: appearance resumes a pending continuation even after the initial fetch succeeded.
    @Test func appearanceResumesTheContinuationWithoutRepeatingTheInitialFetch() async {
        var events: [String] = []
        await FilteredPageContinuationPolicy.runOnAppearance(
            shouldLoadInitial: false,
            loadInitial: { events.append("initial") },
            continueThroughFilteredPages: { events.append("continue") }
        )
        #expect(events == ["continue"])

        events.removeAll()
        await FilteredPageContinuationPolicy.runOnAppearance(
            shouldLoadInitial: true,
            loadInitial: { events.append("initial") },
            continueThroughFilteredPages: { events.append("continue") }
        )
        #expect(events == ["initial", "continue"])
    }

    @Test func cancelledAppearanceSkipsTheContinuation() async {
        let task = Task { @MainActor in
            var events: [String] = []
            await FilteredPageContinuationPolicy.runOnAppearance(
                shouldLoadInitial: true,
                loadInitial: {
                    events.append("initial")
                    withUnsafeCurrentTask { $0?.cancel() }
                },
                continueThroughFilteredPages: { events.append("continue") }
            )
            return events
        }
        #expect(await task.value == ["initial"])
    }
}
