import Foundation
@testable import HackersPub
import Testing

@MainActor
struct BlockedAccountsModelTests {
    private static func page(_ ids: [String], next: String?) -> StubNetworkTransport.Answer {
        let edges = ids.map { id in
            """
            {"__typename": "ActorBlockedActorsConnectionEdge", "cursor": "\(id)", "node": {
                "__typename": "Actor", "id": "\(id)", "name": "<b>\(id)</b>", "rawName": null,
                "handle": "@\(id)@remote.example", "avatarUrl": "https://remote.example/\(id).png",
                "viewerFollowState": "NONE", "viewerFollows": false, "followsViewer": false, "viewerBlocks": true
            }}
            """
        }
        return .data("""
        {"viewer": {"__typename": "Account", "id": "account-1", "actor": {
            "__typename": "Actor", "id": "actor-1", "blockedActors": {
                "__typename": "ActorBlockedActorsConnection", "edges": [\(edges.joined(separator: ","))],
                "pageInfo": {"__typename": "PageInfo", "hasNextPage": \(next != nil),
                    "endCursor": \(next.map { "\"\($0)\"" } ?? "null")}
            }
        }}}
        """)
    }

    private struct Relationships: ActorRelationshipServicing {
        var error: (any Error)?

        func perform(_ action: RelationshipAction, actorID: String) async throws -> ActorRelationshipSnapshot {
            #expect(action == .unblock)
            if let error { throw error }
            return ActorRelationshipSnapshot(
                actorID: actorID,
                followState: .none,
                followsViewer: false,
                viewerBlocks: false
            )
        }
    }

    private func makeModel(
        _ transport: StubNetworkTransport,
        error: (any Error)? = nil
    ) -> BlockedAccountsModel {
        BlockedAccountsModel(
            client: transport.makeClient(),
            relationships: ActorRelationshipCoordinator(service: Relationships(error: error))
        )
    }

    @Test func pagesAreAppended() async {
        let transport = StubNetworkTransport(["BlockedActorsQuery": [
            Self.page(["bob", "carol"], next: "carol"),
            Self.page(["carol", "dave"], next: nil)
        ]])
        let model = makeModel(transport)

        await model.pages.loadIfNeeded()
        #expect(model.accounts.map(\.name) == ["bob", "carol"])
        #expect(model.accounts.first?.handle == "@bob@remote.example")

        model.pages.loader.lastRowAppeared()
        await expectEventually { model.pages.loader.phase == .exhausted }
        #expect(model.accounts.map(\.id) == ["bob", "carol", "dave"])
        #expect(transport.requests.map(\.after) == [nil, "carol"])
    }

    @Test func anUnblockedAccountLeavesTheList() async throws {
        let model = makeModel(StubNetworkTransport(["BlockedActorsQuery": [Self.page(["bob", "carol"], next: nil)]]))
        await model.pages.loadIfNeeded()

        try await model.unblock(#require(model.accounts.first))

        #expect(model.accounts.map(\.id) == ["carol"])
        #expect(model.failure == nil)
    }

    @Test func aFailedUnblockKeepsTheAccountAndSaysWhy() async throws {
        let model = makeModel(
            StubNetworkTransport(["BlockedActorsQuery": [Self.page(["bob"], next: nil)]]),
            error: URLError(.notConnectedToInternet)
        )
        await model.pages.loadIfNeeded()

        try await model.unblock(#require(model.accounts.first))

        #expect(model.accounts.map(\.id) == ["bob"])
        #expect(model.failure?.category == .offline)
    }

    @Test func anExpiredSessionIsAFailureAndNotAnEmptyList() async {
        let model = makeModel(StubNetworkTransport(["BlockedActorsQuery": [.data(#"{"viewer": null}"#)]]))
        await model.pages.loadIfNeeded()

        #expect(model.pages.loader.refreshError?.category == .signedOut)
    }
}

@MainActor
struct AppIconModelTests {
    @Test func aChosenIconIsSelectedOnlyAfterItChanged() async {
        var requested: [String?] = []
        let model = AppIconModel(selected: .logo) { requested.append($0) }

        await model.select(.logo)
        await model.select(.wink)
        await model.select(.logo)

        #expect(requested == ["AppIconWink", nil])
        #expect(model.selected == .logo)
        #expect(!model.hasFailed)
    }

    @Test func aFailureIsShownAndKeepsTheOldIcon() async {
        let model = AppIconModel(selected: .cry) { _ in throw URLError(.unknown) }

        await model.select(.wink)

        #expect(model.selected == .cry)
        #expect(model.hasFailed)
    }

    @Test(arguments: AppIcon.allCases)
    func everyIconIsRecognized(icon: AppIcon) {
        #expect(AppIcon(alternateIconName: icon.alternateIconName) == icon)
    }
}

@MainActor
struct FontDisplayNameTests {
    @Test func theSystemFontIsStoredByIDAndShownTranslated() {
        #expect(FontSettingsManager.displayName(for: "Avenir") == "Avenir")
        #expect(
            FontSettingsManager.displayName(for: FontSettingsManager.systemFontName)
                == NSLocalizedString("fontPicker.systemFont", comment: "")
        )
    }
}
