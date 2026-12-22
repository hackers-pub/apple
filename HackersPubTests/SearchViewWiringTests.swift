import Foundation
@_spi(Unsafe) import ApolloAPI
@testable import HackersPub
import Testing

private typealias SearchPostNode = HackersPub.PostFields

struct SearchViewWiringTests {
    @Test @MainActor func automaticInputPolicySuppressesRouterEchoesAndForwardsToTheSession() async {
        var routerCoordinator = SearchRouterRequestCoordinator()
        var searchText = ""
        var routerSubmissions: [String] = []
        let routerRequest = SearchRequest(query: "router")

        let handledRouterRequest = routerCoordinator.handle(
            routerRequest,
            currentQuery: searchText,
            applyQuery: { searchText = $0 },
            submit: { routerSubmissions.append($0) }
        )
        #expect(handledRouterRequest)

        var automaticRouterSubmissions: [String] = []
        let forwardsRouterEcho = routerCoordinator.handleAutomaticInput(
            routerRequest.query,
            currentQuery: searchText,
            submit: { automaticRouterSubmissions.append($0) }
        )
        #expect(!forwardsRouterEcho)
        #expect(routerSubmissions == ["router"])
        #expect(automaticRouterSubmissions.isEmpty)

        var requestedQueries: [String] = []
        let session = SearchSession(
            request: { query in
                requestedQueries.append(query)
                return SearchResults()
            },
            debounce: .zero
        )
        var sessionCoordinator = SearchRouterRequestCoordinator()

        let forwardsTypedInput = sessionCoordinator.handleAutomaticInput(
            "typing",
            currentQuery: "typing",
            submit: session.inputChanged
        )
        #expect(forwardsTypedInput)
        await expectEventually { requestedQueries == ["typing"] }

        session.selectRecent("saved")
        let forwardsRecentSelectionInput = sessionCoordinator.handleAutomaticInput(
            "saved",
            currentQuery: "saved",
            submit: session.inputChanged
        )
        #expect(forwardsRecentSelectionInput)
        await expectEventually { requestedQueries == ["typing", "saved"] }

        #expect(requestedQueries == ["typing", "saved"])
        session.viewDidDisappear()
    }

    @Test @MainActor func identicalRouterSearchRequestsCarryDistinctNoncesAndForwardIndividually() throws {
        let coordinator = NavigationCoordinator()
        let consumer = ContentViewSearchRequestConsumer(navigationCoordinator: coordinator)
        var forwardedRequests: [SearchRequest] = []

        coordinator.openSearch(query: "swift")
        let firstRequest = try #require(consumer.consume(
            forward: { forwardedRequests.append($0) }
        ))
        coordinator.openSearch(query: "swift")
        let secondRequest = try #require(consumer.consume(
            forward: { forwardedRequests.append($0) }
        ))

        #expect(firstRequest.query == "swift")
        #expect(secondRequest.query == "swift")
        #expect(firstRequest.id != secondRequest.id)
        #expect(forwardedRequests == [firstRequest, secondRequest])
    }

    @Test @MainActor func requestedSearchIsAppliedOnceAndCleared() {
        let coordinator = NavigationCoordinator()
        let consumer = ContentViewSearchRequestConsumer(navigationCoordinator: coordinator)
        var appliedQueries: [String] = []

        coordinator.openSearch(query: "swift")
        let request = consumer.consume { appliedQueries.append($0) }
        #expect(request?.query == "swift")
        #expect(consumer.consume { appliedQueries.append($0) } == nil)
        #expect(appliedQueries == ["swift"])
        #expect(coordinator.requestedSearch == nil)
    }

    @Test func everySearchResultVariantHasOneNavigationOwnerAndVisibleDestination() {
        let actor = SearchActor(
            id: "actor",
            name: "Actor Name",
            handle: "@actor@example.com",
            avatarURL: "https://example.com/avatar.png"
        )
        let normalPost = searchPost(id: "normal", typename: "Note")
        let sharedPost = searchPost(id: "wrapper", typename: "Note", sharedPostID: "original")
        let article = searchPost(id: "article", typename: "Article")

        #expect(SearchResultType.actor(actor).navigationPlan == SearchResultNavigationPlan(
            owner: .actorRow,
            destination: .profile(handle: actor.handle)
        ))
        #expect(SearchResultType.post(normalPost).navigationPlan == SearchResultNavigationPlan(
            owner: .postView,
            destination: .post(id: "normal")
        ))
        #expect(SearchResultType.post(sharedPost).navigationPlan == SearchResultNavigationPlan(
            owner: .postView,
            destination: .post(id: "original")
        ))
        #expect(SearchResultType.post(article).navigationPlan == SearchResultNavigationPlan(
            owner: .postView,
            destination: .post(id: "article")
        ))
        #expect(SearchResultType.resolvedPost(
            id: "resolved",
            url: "https://example.com/resolved"
        ).navigationPlan == SearchResultNavigationPlan(
            owner: .resolvedPostRow,
            destination: .post(id: "resolved")
        ))
    }

    private func searchPost(
        id: String,
        typename: String,
        sharedPostID: String? = nil
    ) -> SearchPostNode {
        let sharedPost = sharedPostID.map { id in
            DataDict(
                data: ["__typename": "Note", "id": id],
                fulfilledFragments: []
            )
        }
        return SearchPostNode(_dataDict: DataDict(
            data: [
                "__typename": typename,
                "id": id,
                "sharedPost": sharedPost
            ],
            fulfilledFragments: [ObjectIdentifier(SearchPostNode.self)]
        ))
    }
}
