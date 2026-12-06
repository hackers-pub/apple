import Foundation
@testable import HackersPub
import Testing

/// F12: Profile Posts, Notes, and Articles tabs continue past a page that the
/// deletion fence filtered entirely, using the same rule as their views.
@MainActor
struct ActorProfileFilteredContinuationTests {
    private func loadedState(hasNextPage: Bool, endCursor: String?) -> ActorProfileTabPageState {
        ActorProfileTabPageState(
            hasLoaded: true,
            isLoading: false,
            hasPreviousPage: false,
            hasNextPage: hasNextPage,
            startCursor: "start",
            endCursor: endCursor,
            errorMessage: nil
        )
    }

    @Test func fullyFilteredFirstPageRequestsContinuation() {
        let state = loadedState(hasNextPage: true, endCursor: "page-1")
        #expect(state.needsFilteredContinuation(visibleCount: 0))
        #expect(!state.needsFilteredContinuation(visibleCount: 1))

        var loading = state
        loading.isLoading = true
        #expect(!loading.needsFilteredContinuation(visibleCount: 0))

        var failed = state
        failed.errorMessage = "offline"
        #expect(!failed.needsFilteredContinuation(visibleCount: 0))

        #expect(!loadedState(hasNextPage: false, endCursor: "page-1").needsFilteredContinuation(visibleCount: 0))
        #expect(!loadedState(hasNextPage: true, endCursor: nil).needsFilteredContinuation(visibleCount: 0))
        #expect(!ActorProfileTabPageState().needsFilteredContinuation(visibleCount: 0))
    }

    @Test func continuationLoadsUntilAPageYieldsVisibleRows() async {
        var state = loadedState(hasNextPage: true, endCursor: "page-1")
        var visible: [String] = []
        var requestedCursors: [String] = []
        // Page 2 is also fully filtered but advances; page 3 holds a visible row.
        let pages: [String: (rows: [String], next: String)] = [
            "page-1": ([], "page-2"),
            "page-2": (["kept"], "page-3")
        ]

        let loads = await FilteredPageContinuationPolicy.drain(
            needsContinuation: { state.needsFilteredContinuation(visibleCount: visible.count) },
            cursor: { state.endCursor },
            loadNext: {
                guard state.hasNextPage, let cursor = state.endCursor, let page = pages[cursor] else { return }
                requestedCursors.append(cursor)
                visible.append(contentsOf: page.rows)
                state.applyLoadMorePage(
                    appendedCount: page.rows.count,
                    nextEndCursor: page.next,
                    hasNextPage: true
                )
            }
        )

        #expect(loads == 2)
        #expect(requestedCursors == ["page-1", "page-2"])
        #expect(visible == ["kept"])
        #expect(!state.needsFilteredContinuation(visibleCount: visible.count))
    }

    @Test func continuationStopsWhenAPageMakesNoProgress() async {
        var state = loadedState(hasNextPage: true, endCursor: "page-1")
        var requestedCursors: [String] = []

        let loads = await FilteredPageContinuationPolicy.drain(
            needsContinuation: { state.needsFilteredContinuation(visibleCount: 0) },
            cursor: { state.endCursor },
            loadNext: {
                guard let cursor = state.endCursor else { return }
                requestedCursors.append(cursor)
                state.applyLoadMorePage(appendedCount: 0, nextEndCursor: cursor, hasNextPage: true)
            }
        )

        #expect(loads == 1)
        #expect(requestedCursors == ["page-1"])
        #expect(!state.hasNextPage)
        #expect(!state.needsFilteredContinuation(visibleCount: 0))
    }

    @Test func profileTabsRunTheContinuationAfterFirstPageLoads() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let supplemental = try String(
            contentsOf: root.appending(path: "HackersPub/Views/Profile/ActorProfileSupplementalLoading.swift"),
            encoding: .utf8
        )
        let posts = try String(
            contentsOf: root.appending(path: "HackersPub/Views/Profile/ActorProfilePostLoading.swift"),
            encoding: .utf8
        )

        #expect(supplemental.components(separatedBy: "await continueThroughFilteredNotes()").count - 1 == 2)
        #expect(supplemental.components(separatedBy: "await continueThroughFilteredArticles()").count - 1 == 2)
        #expect(posts.components(separatedBy: "await continueThroughFilteredPosts()").count - 1 == 2)
        #expect(posts.contains("postsPageState.needsFilteredContinuation(visibleCount: posts.count)"))
        #expect(posts.contains("notesPageState.needsFilteredContinuation(visibleCount: notes.count)"))
        #expect(posts.contains("articlesPageState.needsFilteredContinuation(visibleCount: articles.count)"))
    }

    // R4: each tab gates only its first page on `hasLoaded`; a continuation that
    // a tab switch or navigation cancelled resumes when the tab appears again.
    @Test func profileTabAppearanceResumesContinuationOutsideTheInitialGate() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let posts = try String(
            contentsOf: root.appending(path: "HackersPub/Views/Profile/ActorProfilePostLoading.swift"),
            encoding: .utf8
        )

        for (state, drain) in [
            ("postsPageState", "continueThroughFilteredPosts"),
            ("notesPageState", "continueThroughFilteredNotes"),
            ("articlesPageState", "continueThroughFilteredArticles")
        ] {
            #expect(!posts.contains("if !\(state).hasLoaded {"))
            #expect(posts.contains("shouldLoadInitial: !\(state).hasLoaded,"))
            #expect(posts.contains("continueThroughFilteredPages: { await \(drain)() }"))
        }
    }

    @Test func cancelledTabContinuationResumesOnAppearance() async {
        // A loaded tab whose continuation was cancelled: idle, zero rows, cursor kept.
        var state = loadedState(hasNextPage: true, endCursor: "page-1")
        var visible: [String] = []
        var initialLoads = 0

        await FilteredPageContinuationPolicy.runOnAppearance(
            shouldLoadInitial: !state.hasLoaded,
            loadInitial: { initialLoads += 1 },
            continueThroughFilteredPages: {
                await FilteredPageContinuationPolicy.drain(
                    needsContinuation: { state.needsFilteredContinuation(visibleCount: visible.count) },
                    cursor: { state.endCursor },
                    loadNext: {
                        visible.append("kept")
                        state.applyLoadMorePage(appendedCount: 1, nextEndCursor: "page-2", hasNextPage: false)
                    }
                )
            }
        )

        #expect(initialLoads == 0)
        #expect(visible == ["kept"])
    }
}
