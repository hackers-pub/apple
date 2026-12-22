@testable import HackersPub
import Testing

private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}

@MainActor
@Suite("Paged loader interleavings")
struct PagedLoaderInterleavingTests {
    private static let pages = [[1, 2], [3], [], [4, 5], [], [], [], [], [], [], [6], [7, 8]]
    private static let expectedRows = pages.flatMap(\.self)

    @Test("Random interleavings lose, repeat and reorder nothing", arguments: [false, true])
    func randomInterleavings(mergesRefresh: Bool) async {
        for seed in 0 ..< 60 as Range<UInt64> {
            var random = SeededGenerator(state: seed)
            let list = PagedFixture(pages: Self.pages, mergesRefresh: mergesRefresh)

            for step in 0 ..< 50 {
                await performRandomStep(on: list, using: &random, at: "seed \(seed) step \(step)")
                checkInvariants(of: list, at: "seed \(seed) step \(step)")
            }

            await readToEnd(of: list)
            #expect(list.rows == Self.expectedRows, "seed \(seed)")
            while !list.pending.isEmpty {
                await list.fail()
            }
        }
    }

    private func performRandomStep(
        on list: PagedFixture,
        using random: inout SeededGenerator,
        at place: String
    ) async {
        switch Int.random(in: 0 ..< 10, using: &random) {
        case 0 ... 2:
            await appear(on: list, at: place)
        case 3:
            await list.refresh()
        case 4:
            await retry(on: list, at: place)
        case let choice:
            // Any response may come next, including one that a refresh overtook.
            guard !list.pending.isEmpty else { return }
            let index = Int.random(in: 0 ..< list.pending.count, using: &random)
            if choice < 8 {
                await list.succeed(at: index)
            } else {
                await list.fail(at: index)
            }
        }
    }

    private func appear(on list: PagedFixture, at place: String) async {
        let phase = list.loader.phase
        let requestCount = list.log.count
        await list.appear()
        if case .loading = phase {
            #expect(list.log.count == requestCount, "A second request started at \(place)")
        }
    }

    private func retry(on list: PagedFixture, at place: String) async {
        let phase = list.loader.phase
        let requestCount = list.log.count
        await list.retry()
        switch phase {
        case let .failed(request, _), let .paused(request):
            #expect(list.log.count == requestCount + 1, "\(place)")
            #expect(list.log.last == request, "Retry sent another request at \(place)")
        case .idle, .loading, .exhausted:
            #expect(list.log.count == requestCount, "\(place)")
        }
    }

    private func checkInvariants(of list: PagedFixture, at place: String) {
        // Pages arrive once each, in order, with no gap.
        #expect(list.appliedPages == Array(0 ..< list.appliedPages.count), "\(place)")
        #expect(list.rows == Array(Self.expectedRows.prefix(list.rows.count)), "\(place)")
        if case let .loading(request) = list.loader.phase {
            // The newest request is the one the loader waits for.
            #expect(list.log.last == request, "\(place)")
            #expect(list.pending.last?.request == request, "\(place)")
        }
    }

    /// From any state, a reader who scrolls and retries reaches the end.
    private func readToEnd(of list: PagedFixture) async {
        for _ in 0 ..< 100 {
            switch list.loader.phase {
            case .idle where !list.loader.hasLoaded: await list.refresh()
            case .idle: await list.appear()
            case .failed, .paused: await list.retry()
            case .loading: await list.succeed(at: list.pending.count - 1)
            case .exhausted: return
            }
        }
    }
}
