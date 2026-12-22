import Foundation
@testable import HackersPub
import Testing

/// A list of numbered pages whose responses the test releases by hand.
@MainActor
final class PagedFixture {
    struct Call {
        let request: PageRequest<Int>
        let continuation: CheckedContinuation<PageResult<Int>, any Error>
    }

    let pages: [[Int]]
    let mergesRefresh: Bool
    private(set) var rows: [Int] = []
    private(set) var log: [PageRequest<Int>] = []
    private(set) var appliedPages: [Int] = []
    private(set) var pending: [Call] = []
    private(set) var loader: PagedLoader<Int>!
    private var answeredCount = 0
    private var receivedAnswerCount = 0
    private var refreshCount = 0

    /// `mergesRefresh` keeps loaded rows on refresh, as merging feeds do.
    init(pages: [[Int]], mergesRefresh: Bool = false) {
        self.pages = pages
        self.mergesRefresh = mergesRefresh
        loader = PagedLoader(context: .timeline) { [unowned self] request in
            log.append(request)
            defer { receivedAnswerCount += 1 }
            return try await withCheckedThrowingContinuation { continuation in
                pending.append(Call(request: request, continuation: continuation))
            }
        }
    }

    convenience init(pageCount: Int, mergesRefresh: Bool = false) {
        self.init(pages: (0 ..< pageCount).map { [$0 * 10, $0 * 10 + 1] }, mergesRefresh: mergesRefresh)
    }

    func succeed(at index: Int = 0) async {
        guard let call = takeCall(at: index) else { return }
        call.continuation.resume(returning: page(for: call.request))
        await settle()
    }

    func fail(at index: Int = 0) async {
        guard let call = takeCall(at: index) else { return }
        call.continuation.resume(throwing: URLError(.timedOut))
        await settle()
    }

    /// Starts a refresh without waiting for its response.
    @discardableResult
    func refresh() async -> Task<Void, Never> {
        let count = refreshCount
        let task = Task {
            refreshCount += 1
            await loader.refresh()
        }
        await wait { refreshCount > count }
        await settle()
        return task
    }

    func appear() async {
        loader.lastRowAppeared()
        await settle()
    }

    func retry() async {
        loader.retry()
        await settle()
    }

    /// Waits until every request has reached the fixture and every answer has reached the loader, which
    /// handles an answer in the same turn of the main actor.
    func settle() async {
        await wait { log.count == Int(loader.lastRequestID) && receivedAnswerCount == answeredCount }
    }

    private func wait(until isDone: () -> Bool) async {
        for _ in 0 ..< 100_000 {
            if isDone() { return }
            await Task.yield()
        }
        Issue.record("The loader did not settle")
    }

    private func takeCall(at index: Int) -> Call? {
        guard pending.indices.contains(index) else {
            Issue.record("No request \(index) is waiting for an answer")
            return nil
        }
        answeredCount += 1
        return pending.remove(at: index)
    }

    private func page(for request: PageRequest<Int>) -> PageResult<Int> {
        let index = switch request {
        case .first: 0
        case let .after(cursor): cursor
        }
        let isMerge = request == .first && mergesRefresh && !rows.isEmpty
        let apply: @MainActor () -> PageResult<Int>.RowChange = { [unowned self] in
            if request == .first, !isMerge {
                rows = []
                appliedPages = []
            }
            let new = pages[index].filter { !rows.contains($0) }
            rows += new
            if !isMerge {
                appliedPages.append(index)
            }
            return .init(inserted: new.count, total: rows.count)
        }
        if isMerge {
            return PageResult(continuation: .unchanged, apply: apply)
        }
        return PageResult(next: index + 1, hasMore: index + 1 < pages.count, apply: apply)
    }
}
