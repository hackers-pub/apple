import Apollo
import Foundation
@testable import HackersPub
import Testing

struct TimelineProductionWiringTests {
    @Test func allTimelineQueriesUseTheSharedRefreshCoordinatorAndTypedSources() throws {
        let source = try source(named: "HackersPub/Views/TimelineFeedController.swift")

        #expect(source.occurrenceCount(of: "TimelineRefreshCoordinator(") == 1)
        #expect(source.occurrenceCount(of: "limits: .production") == 1)
        #expect(source.occurrenceCount(of: "fetchRefreshPage: {") == 3)
        #expect(source.contains("TimelineInitialRequestFactory.publicTimeline()"))
        #expect(source.contains("TimelineInitialRequestFactory.personalTimeline()"))
        #expect(source.contains("TimelineInitialRequestFactory.localTimeline()"))
        #expect(source.occurrenceCount(of: "postListItemIdentity(rowID: $0.timelineListID, post: $0.node)") == 3)
        #expect(!source.contains("fetchFreshFirstPage"))
    }

    @Test func typedInitialRequestsUseCacheAndNetworkForAllTimelineQueries() {
        let publicRequest: TimelineInitialRequest<HackersPub.PublicTimelineQuery> =
            TimelineInitialRequestFactory.publicTimeline()
        let personalRequest: TimelineInitialRequest<HackersPub.PersonalTimelineQuery> =
            TimelineInitialRequestFactory.personalTimeline()
        let localRequest: TimelineInitialRequest<HackersPub.LocalTimelineQuery> =
            TimelineInitialRequestFactory.localTimeline()

        #expect(publicRequest.cachePolicy == .cacheAndNetwork)
        #expect(personalRequest.cachePolicy == .cacheAndNetwork)
        #expect(localRequest.cachePolicy == .cacheAndNetwork)

        #expect(publicRequest.query.after == .none)
        #expect(publicRequest.query.before == .none)
        #expect(publicRequest.query.first == .some(20))
        #expect(publicRequest.query.last == .none)

        #expect(personalRequest.query.after == .none)
        #expect(personalRequest.query.before == .none)
        #expect(personalRequest.query.first == .some(20))
        #expect(personalRequest.query.last == .none)

        #expect(localRequest.query.after == .none)
        #expect(localRequest.query.before == .none)
        #expect(localRequest.query.first == .some(20))
        #expect(localRequest.query.last == .none)
    }

    private func source(named relativePath: String) throws -> String {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: repositoryRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }
}

private extension String {
    func occurrenceCount(of needle: String) -> Int {
        components(separatedBy: needle).count - 1
    }
}
