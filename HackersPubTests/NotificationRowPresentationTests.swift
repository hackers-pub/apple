import Apollo
import Foundation
@testable import HackersPub
import SwiftUI
import Testing

@Suite("Notification row presentation")
struct NotificationRowPresentationTests {
    private func notification(
        _ typename: String,
        extra: String = "",
        actors: Int = 1,
        hasMoreActors: Bool = false
    ) async throws -> NotificationItem {
        let actorEdges = (0 ..< actors).map { index in
            #"{"__typename": "Edge", "node": \#(PostJSON.actor("actor\(index)"))}"#
        }
        let json = """
        {"viewer": {"__typename": "Account", "id": "viewer", "unreadNotificationsCount": 0, "notifications":
          {"__typename": "Connection", "pageInfo": {"__typename": "PageInfo", "hasPreviousPage": false,
             "hasNextPage": false, "startCursor": null, "endCursor": null},
           "edges": [{"__typename": "Edge", "cursor": "c", "node":
             {"__typename": "\(typename)", "id": "n", "uuid": "n", "created": "2026-01-01T00:00:00Z",
              "actors": {"__typename": "Actors", "edges": [\(actorEdges.joined(separator: ","))],
                         "pageInfo": {"__typename": "PageInfo", "hasNextPage": \(hasMoreActors)}}\(extra)}}]}}}
        """
        let data = try await HackersPub.NotificationsQuery.Data(data: PostJSON.object(json))
        return try #require(data.viewer?.notifications.edges.first?.node)
    }

    private static let postTypes: [(String, NotificationMessageKind, String, Color)] = [
        ("MentionNotification", .mentioned, "at", .purple),
        ("ReplyNotification", .replied, "arrowshape.turn.up.left", .green),
        ("QuoteNotification", .quoted, "quote.bubble", .orange),
        ("ShareNotification", .shared, "arrow.2.squarepath", .blue),
        ("PollEndedNotification", .pollEnded, "chart.bar", .indigo),
        ("SharedPostUpdatedNotification", .sharedPostUpdated, "arrow.2.squarepath", .blue),
        ("QuotedPostUpdatedNotification", .quotedPostUpdated, "quote.bubble", .orange)
    ]

    @Test("Every type about a post has its icon, its sentence and its post", arguments: postTypes.indices)
    func presentsPostTypes(index: Int) async throws {
        let (typename, kind, icon, color) = Self.postTypes[index]
        let available = try await notification(typename, extra: #", "post": \#(PostJSON.note("post"))"#)
        let presentation = try #require(NotificationRowPresentation(available))
        #expect(presentation.kind == kind)
        #expect(presentation.icon == icon)
        #expect(presentation.color == color)
        guard case .preview = presentation.post else {
            Issue.record("Expected a preview of the post")
            return
        }

        let missing = try await notification(typename, extra: #", "post": null"#)
        guard case .unavailable = try #require(NotificationRowPresentation(missing)).post else {
            Issue.record("Expected the post to be reported as unavailable")
            return
        }
    }

    @Test("Types that are not about a post show only their sentence", arguments: [
        ("FollowNotification", "", NotificationMessageKind.followed, "person.badge.plus"),
        ("OrganizationInvitationNotification", #", "membership": null"#, .organizationInvitation, "building.2"),
        (
            "OrganizationConversionRequestNotification", conversionRequest,
            .organizationConversionRequest, "arrow.triangle.2.circlepath"
        )
    ])
    func summaryTypes(typename: String, extra: String, kind: NotificationMessageKind, icon: String) async throws {
        let presentation = try #require(try await NotificationRowPresentation(notification(typename, extra: extra)))
        #expect(presentation.kind == kind)
        #expect(presentation.icon == icon)
        guard case .none = presentation.post else {
            Issue.record("Expected no post")
            return
        }
    }

    @Test("BUG-15n: names are plain text, with entities decoded once")
    func actorNames() async throws {
        let item = try await notification("FollowNotification")
        let actor = try #require(item.actors.edges.first?.node)
        #expect(notificationActorName(actor) == "actor0")
        let presentation = try #require(NotificationRowPresentation(item))
        #expect(presentation.message(for: item)
            == NotificationMessageFormatter.format(actorNames: ["actor0"], kind: .followed))
    }

    @Test("An unknown type has no presentation")
    func unknownType() async throws {
        #expect(try await NotificationRowPresentation(notification("FutureNotification")) == nil)
    }

    @Test("More actors than the server listed show as an open count")
    func hasMoreActors() async throws {
        let exact = try await notification("FollowNotification", actors: 3)
        let open = try await notification("FollowNotification", actors: 3, hasMoreActors: true)
        let presentation = try #require(NotificationRowPresentation(exact))
        let actors = ["actor0", "actor1", "actor2"]
        #expect(presentation.message(for: exact)
            == NotificationMessageFormatter.format(actorNames: actors, kind: .followed, hasMoreActors: false))
        #expect(presentation.message(for: open)
            == NotificationMessageFormatter.format(actorNames: actors, kind: .followed, hasMoreActors: true))
        #expect(presentation.message(for: exact) != presentation.message(for: open))
    }
}

private let conversionRequest = """
, "request": {"__typename": "OrganizationConversionRequest", "uuid": "request", "accepted": null,
  "account": {"__typename": "Account", "id": "team", "name": "Team", "handle": "@team@example.com",
              "actor": \(PostJSON.actor("team"))}}
"""
