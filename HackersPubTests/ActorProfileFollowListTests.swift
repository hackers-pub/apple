import Foundation
@testable import HackersPub
import Testing

@MainActor
@Suite("Follower and following lists")
struct ActorProfileFollowListTests {
    private static let followersQuery = HackersPub.ActorFollowersQuery.operationName
    private static let followeesQuery = HackersPub.ActorFolloweesQuery.operationName
    private let relationships = makeVisibility().relationships

    private func page(
        _ field: String,
        _ people: [(id: String, accepted: Bool)],
        end: String? = nil
    ) -> StubNetworkTransport.Answer {
        let edges = people.map { person in
            """
            {"__typename": "Edge", "cursor": "c", "accepted": \(person.accepted ? #""2026-01-01T00:00:00Z""# : "null"),
             "node": {"__typename": "Actor", "id": "\(person.id)", "name": "\(person.id)", "rawName": "\(person.id)",
              "handle": "@\(person.id)@example.com", "avatarUrl": "https://example.com/a.webp", "isViewer": false,
              "viewerFollowState": "NONE", "viewerFollows": false, "followsViewer": false, "viewerBlocks": false}}
            """
        }
        return .data("""
        {"node": {"__typename": "Actor", "id": "bob", "\(field)": {"__typename": "Connection", "totalCount": 1,
          "edges": [\(edges.joined(separator: ","))],
          "pageInfo": {"__typename": "PageInfo", "hasNextPage": \(end != nil),
                       "endCursor": \(end.map { "\"\($0)\"" } ?? "null")}}}}
        """)
    }

    private func makeModel(
        _ kind: ActorFollowListKind,
        isViewer: Bool = false,
        _ transport: StubNetworkTransport
    ) -> ActorFollowListModel {
        ActorFollowListModel(
            kind: kind,
            actorID: "bob",
            isViewer: isViewer,
            client: transport.makeClient(),
            relationships: relationships
        )
    }

    @Test("Requests that await approval appear, labeled, only in your own list")
    func requests() async {
        for isViewer in [true, false] {
            let transport = StubNetworkTransport([
                Self.followeesQuery: [page("followees", [("ada", true), ("pending", false)])]
            ])
            let model = makeModel(.following, isViewer: isViewer, transport)
            await model.people.loadIfNeeded()
            #expect(model.visiblePeople.map(\.actor.id) == (isViewer ? ["ada", "pending"] : ["ada"]))
            #expect(model.visiblePeople.map(\.isRequested) == (isViewer ? [false, true] : [false]))
        }
    }

    @Test("A page of nothing but left-out requests is skipped")
    func skipsFilteredPages() async {
        let transport = StubNetworkTransport([Self.followeesQuery: [
            page("followees", [("pending", false)], end: "one"), page("followees", [("ada", true)])
        ]])
        let model = makeModel(.following, transport)
        await model.people.loadIfNeeded()
        await expectEventually { model.visiblePeople.map(\.actor.id) == ["ada"] }
        #expect(transport.requests.map(\.after) == [nil, "one"])
    }

    @Test("Followers page forward, and blocked people leave the list")
    func followers() async {
        let transport = StubNetworkTransport([Self.followersQuery: [
            page("followers", [("ada", true)], end: "one"), page("followers", [("ada", true), ("carol", true)])
        ]])
        let model = makeModel(.followers, transport)
        await model.people.loadIfNeeded()
        model.people.loader.lastRowAppeared()
        await expectEventually { model.visiblePeople.map(\.actor.id) == ["ada", "carol"] }

        relationships.seed(
            ActorRelationshipSnapshot(actorID: "ada", followState: .none, followsViewer: false, viewerBlocks: true),
            generation: relationships.beginFetch()
        )
        #expect(model.visiblePeople.map(\.actor.id) == ["carol"])
    }

    @Test("A missing profile is a failure, not an empty list")
    func missingActor() async {
        let model = makeModel(.followers, StubNetworkTransport([Self.followersQuery: [.data(#"{"node": null}"#)]]))
        await model.people.loadIfNeeded()
        #expect(model.people.loader.refreshError?.category == .notFound)
    }
}
