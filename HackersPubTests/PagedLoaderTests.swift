import Foundation
@testable import HackersPub
import SwiftUI
import Testing
import UIKit

@MainActor
@Suite("Paged loader")
struct PagedLoaderTests {
    private static let timeout = UserFacingError(category: .timedOut, context: .timeline)

    @Test("Demand raised during a refresh is served when it ends")
    func demandDuringRefresh() async {
        let list = PagedFixture(pageCount: 4)
        await list.refresh()
        await list.succeed()
        await list.refresh()
        await list.appear()
        #expect(list.log == [.first, .first])

        await list.succeed()
        #expect(list.log == [.first, .first, .after(1)])
        await list.succeed()
        #expect(list.rows == [0, 1, 10, 11])
        #expect(list.loader.phase == .idle)
    }

    @Test("A row that appears twice during a page request loads one page")
    func repeatedDemandLoadsOnePage() async {
        let list = PagedFixture(pageCount: 4)
        await list.refresh()
        await list.succeed()
        await list.appear()
        await list.appear()
        await list.succeed()
        #expect(list.log == [.first, .after(1)])
    }

    @Test("Retry repeats the failed page and its cursor")
    func retryRepeatsCursor() async {
        let list = PagedFixture(pageCount: 4)
        await list.refresh()
        await list.succeed()
        await list.appear()
        await list.succeed()
        await list.appear()
        await list.fail()
        #expect(list.loader.phase == .failed(.after(2), Self.timeout))

        await list.appear()
        #expect(list.log.count == 3, "Scrolling must not hammer a failing page")
        await list.retry()
        #expect(list.log.last == .after(2))
        await list.succeed()
        #expect(list.rows == [0, 1, 10, 11, 20, 21])
    }

    @Test("Retry repeats a failed first load")
    func retryRepeatsFirstLoad() async {
        let list = PagedFixture(pageCount: 2)
        await list.refresh()
        await list.fail()
        #expect(list.loader.phase == .failed(.first, Self.timeout))
        #expect(!list.loader.hasLoaded)
        await list.retry()
        #expect(list.log == [.first, .first])
        await list.succeed()
        #expect(list.loader.refreshError == nil)
        #expect(list.loader.phase == .idle)
    }

    @Test("A failed refresh keeps paging and its error stays visible")
    func failedRefreshKeepsPaging() async {
        let list = PagedFixture(pageCount: 3)
        await list.refresh()
        await list.succeed()
        await list.refresh()
        await list.fail()
        await list.appear()
        await list.succeed()
        #expect(list.rows == [0, 1, 10, 11])
        #expect(list.loader.refreshError == Self.timeout)
    }

    @Test("A page overtaken by a refresh is dropped and requested again", arguments: [false, true])
    func refreshOvertakesPage(refreshSucceeds: Bool) async {
        let list = PagedFixture(pageCount: 3)
        await list.refresh()
        await list.succeed()
        await list.appear()
        await list.refresh()
        #expect(list.loader.phase == .loading(.first))

        // The old page answers first; its rows must not appear.
        await list.succeed(at: 0)
        #expect(list.rows == [0, 1])
        #expect(list.loader.phase == .loading(.first))

        if refreshSucceeds {
            await list.succeed()
        } else {
            await list.fail()
        }
        #expect(list.log == [.first, .after(1), .first, .after(1)])
        await list.succeed()
        #expect(list.rows == [0, 1, 10, 11])
    }

    @Test("A merged refresh continues from the end of the loaded rows")
    func mergedRefreshKeepsPosition() async {
        let list = PagedFixture(pageCount: 4, mergesRefresh: true)
        await list.refresh()
        await list.succeed()
        await list.appear()
        await list.succeed()
        await list.appear()
        await list.fail()
        await list.refresh()
        await list.succeed()
        // The failed page is asked for again, not lost with its error.
        #expect(list.log.last == .after(2))
        await list.succeed()
        #expect(list.rows == [0, 1, 10, 11, 20, 21])
    }

    @Test("A failed refresh keeps an earlier page failure retryable")
    func failedRefreshKeepsPageFailure() async {
        let list = PagedFixture(pageCount: 3)
        await list.refresh()
        await list.succeed()
        await list.appear()
        await list.fail()
        await list.refresh()
        await list.fail()
        #expect(list.loader.phase == .failed(.after(1), Self.timeout))
        #expect(list.loader.refreshError == Self.timeout)
    }

    @Test("Empty pages are skipped, but not without end")
    func emptyPagesPause() async {
        let list = PagedFixture(pages: [[1], [], [2]] + Array(repeating: [], count: 6) + [[3]])
        await list.refresh()
        await list.succeed()
        await list.appear()
        await list.succeed()
        #expect(list.log.last == .after(2), "Page 1 added nothing")
        await list.succeed()
        #expect(list.rows == [1, 2])
        #expect(list.loader.phase == .idle)

        await list.appear()
        while !list.pending.isEmpty {
            await list.succeed()
        }
        #expect(list.loader.phase == .paused(.after(8)))
        await list.appear()
        #expect(list.pending.isEmpty, "Only the reader resumes a paused list")

        await list.retry()
        await list.succeed()
        await list.succeed()
        #expect(list.rows == [1, 2, 3])
        #expect(list.loader.phase == .exhausted)
    }

    @Test("An empty page that repeats its cursor ends the list")
    func repeatedCursorEnds() async {
        var requestCount = 0
        let loader = PagedLoader<Int>(context: .search) { request in
            requestCount += 1
            return PageResult(next: 7, hasMore: true) {
                .init(inserted: request == .first ? 1 : 0, total: 1)
            }
        }
        await loader.refresh()
        loader.lastRowAppeared()
        while case .loading = loader.phase {
            await Task.yield()
        }
        #expect(requestCount == 2)
        #expect(loader.phase == .exhausted)
    }

    @Test("Concurrent refreshes share one request, and a cancelled caller does not stop it")
    func refreshesAreJoined() async {
        let list = PagedFixture(pageCount: 2)
        let first = await list.refresh()
        await list.refresh()
        first.cancel()
        await list.settle()
        #expect(list.log == [.first])
        await list.succeed()
        #expect(list.rows == [0, 1])
    }

    @Test("A reset drops the response that is on its way")
    func resetDropsResponse() async {
        let list = PagedFixture(pageCount: 2)
        await list.refresh()
        list.loader.reset()
        await list.succeed()
        #expect(list.rows.isEmpty)
        #expect(list.loader.phase == .idle)
        #expect(!list.loader.hasLoaded)
    }

    @Test("The footer fills the screen and then stops")
    func footerLoadsOnlyVisiblePages() async throws {
        var rowCount = 0
        let loader = PagedLoader<Int>(context: .timeline) { request in
            let page = if case let .after(cursor) = request { cursor } else { 0 }
            return PageResult(next: page + 1, hasMore: page < 40) {
                rowCount += 2
                return .init(inserted: 2, total: rowCount)
            }
        }
        await loader.refresh()

        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 800)
        window.rootViewController = UIHostingController(
            rootView: FooterHarness(loader: loader, rowCount: { rowCount })
        )
        window.isHidden = false
        defer { window.isHidden = true }

        // 800 points hold eight rows of 100 points: four pages.
        for _ in 0 ..< 200 where rowCount < 8 {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(rowCount >= 8)
        try await Task.sleep(for: .milliseconds(300))
        #expect(rowCount <= 24, "Pages beyond the screen must wait")
    }
}

private struct FooterHarness: View {
    let loader: PagedLoader<Int>
    let rowCount: () -> Int

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(0 ..< (loader.finishedRequestCount * 2), id: \.self) { row in
                    Text(verbatim: "Row \(row)").frame(height: 100)
                }
                PagingFooter(loader: loader)
            }
        }
    }
}
