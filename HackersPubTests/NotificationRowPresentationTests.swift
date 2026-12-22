import Apollo
import Foundation
@testable import HackersPub
import Observation
import SwiftUI
import Synchronization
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
        #expect(presentation.message == .actors(kind))
        #expect(presentation.icon == icon)
        #expect(presentation.color == color)
        guard case .preview = presentation.attachment else {
            Issue.record("Expected a preview of the post")
            return
        }

        let missing = try await notification(typename, extra: #", "post": null"#)
        guard case .unavailable = try #require(NotificationRowPresentation(missing)).attachment else {
            Issue.record("Expected the post to be reported as unavailable")
            return
        }
    }

    @Test("A post deleted after the notification was loaded is no longer shown")
    @MainActor
    func deletedPost() async throws {
        let store = PostInteractionStore()
        let item = try await notification("MentionNotification", extra: #", "post": \#(PostJSON.note("post"))"#)
        let presentation = try #require(NotificationRowPresentation(item))
        let isRedrawn = Mutex(false)
        let shown = withObservationTracking {
            presentation.currentAttachment(in: store)
        } onChange: {
            isRedrawn.withLock { $0 = true }
        }
        guard case .preview = shown else {
            Issue.record("Expected a preview of the post")
            return
        }

        // The post is opened only after the notification was drawn.
        _ = store.entry(for: PostInteractionSeed(
            postID: "post", actorID: "viewer", viewerHasShared: false, viewerHasBookmarked: false,
            shares: 0, quotes: 0, replies: 0, reactions: 1
        ))
        try store.commit(#require(store.begin(.delete, on: "post")), server: nil)
        #expect(isRedrawn.withLock { $0 })
        guard case .unavailable = presentation.currentAttachment(in: store) else {
            Issue.record("Expected the post to be reported as unavailable")
            return
        }
    }

    @Test("Types that are not about a post show only their sentence", arguments: [
        ("FollowNotification", "", NotificationMessageKind.followed, "person.badge.plus"),
        (
            "OrganizationConversionRequestNotification", conversionRequest,
            .organizationConversionRequest, "arrow.triangle.2.circlepath"
        )
    ])
    func summaryTypes(typename: String, extra: String, kind: NotificationMessageKind, icon: String) async throws {
        let presentation = try #require(try await NotificationRowPresentation(notification(typename, extra: extra)))
        #expect(presentation.message == .actors(kind))
        #expect(presentation.icon == icon)
        guard case .none = presentation.attachment else {
            Issue.record("Expected nothing below the sentence")
            return
        }
    }

    @Test("UX-5p: a changed article names the languages to review")
    func translationSourceChanged() async throws {
        func presentation(_ extra: String) async throws -> NotificationRowPresentation {
            try #require(try await NotificationRowPresentation(
                notification("ArticleTranslationSourceChangedNotification", extra: extra, actors: 0)
            ))
        }
        let article = #""article": {"__typename": "Article", "id": "article", "name": "Title", "url": null}"#
        let changed = try await presentation(#", "languages": ["ko", "ja"], \#(article)"#)
        #expect(changed.message == .translationSourceChanged(needsReview: true))
        guard case let .article(id, title, languages) = changed.attachment else {
            Issue.record("Expected the article")
            return
        }
        #expect(id == "article")
        #expect(title == "Title")
        #expect(languages == ["ko", "ja"].compactMap { Locale.current.localizedString(forIdentifier: $0) })

        // The server sends no languages to someone who lost access.
        let withoutAccess = try await presentation(#", "languages": [], \#(article)"#)
        #expect(withoutAccess.message == .translationSourceChanged(needsReview: false))
        let deleted = try await presentation(#", "languages": ["ko"], "article": null"#)
        #expect(deleted.message == .translationSourceChanged(needsReview: false))
        guard case .deletedArticle = deleted.attachment else {
            Issue.record("Expected the article to be reported as deleted")
            return
        }
    }

    @Test("UX-5p: granted invitations name a moderator only when there is exactly one", arguments: [
        (false, 1, false, "actor0"), (true, 0, false, nil), (false, 2, false, nil), (false, 1, true, nil)
    ] as [(Bool, Int, Bool, String?)])
    func invitationsGranted(automatic: Bool, actors: Int, hasMore: Bool, name: String?) async throws {
        let item = try await notification(
            "InvitationGrantedNotification",
            extra: #", "amount": 3, "automatic": \#(automatic)"#,
            actors: actors,
            hasMoreActors: hasMore
        )
        let presentation = try #require(NotificationRowPresentation(item))
        #expect(presentation.message == .invitationsGranted(3, grantedBy: name))
    }

    @Test("An organization invitation carries the organization, or says that it was withdrawn")
    func organizationInvitation() async throws {
        let open = try await notification("OrganizationInvitationNotification", extra: organizationMembership)
        guard case let .invitation(invitation) = try #require(NotificationRowPresentation(open)).attachment else {
            Issue.record("Expected an invitation")
            return
        }
        #expect(invitation.organization.id == "team")
        let withdrawn = try await notification("OrganizationInvitationNotification", extra: #", "membership": null"#)
        guard case .withdrawnInvitation = try #require(NotificationRowPresentation(withdrawn)).attachment else {
            Issue.record("Expected a withdrawn invitation")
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

private let organizationMembership = """
, "membership": {"__typename": "OrganizationMembership", "role": "MEMBER", "accepted": null,
  "organization": {"__typename": "Account", "id": "team", "name": "Team", "handle": "@team@example.com",
                   "actor": \(PostJSON.actor("team"))}}
"""

private let conversionRequest = """
, "request": {"__typename": "OrganizationConversionRequest", "uuid": "request", "accepted": null,
  "account": {"__typename": "Account", "id": "team", "name": "Team", "handle": "@team@example.com",
              "actor": \(PostJSON.actor("team"))}}
"""
