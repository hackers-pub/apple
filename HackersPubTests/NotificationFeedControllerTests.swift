import Apollo
import ApolloAPI
import Foundation
@testable import HackersPub
import SwiftUI
import Testing
import UIKit

private let alice = NotificationReadSession(accountID: "alice", sessionToken: "token")
private let bob = NotificationReadSession(accountID: "bob", sessionToken: "other")

/// Answers page requests by cursor and records them.
@MainActor
private final class NotificationServer {
    var pages: [String?: Result<NotificationsPage, any Error>] = [:]
    let relationships = makeVisibility().relationships
    private(set) var requests: [String?] = []
    private(set) var marks: [String] = []
    private var holds = false
    private var held: [CheckedContinuation<Void, Never>] = []

    lazy var controller = NotificationFeedController(relationships: relationships) { [weak self] cursor, _ in
        guard let self else { throw CancellationError() }
        requests.append(cursor)
        if holds {
            await withCheckedContinuation { held.append($0) }
        }
        return try pages[cursor, default: .failure(URLError(.badServerResponse))].get()
    }

    lazy var readState = NotificationReadState(
        mark: { [weak self] in self?.marks.append($0) },
        fetchUnreadCount: { _ in 0 }
    )

    func answer(
        after cursor: String? = nil,
        _ ids: [String],
        end: String? = nil,
        unread: Int = 0,
        account: String = "alice"
    ) async throws {
        pages[cursor] = try await .success(NotificationsPage(
            accountID: account,
            unreadCount: unread,
            page: NotificationFeedPage(items: notificationEdges(ids), endCursor: end, hasNextPage: end != nil)
        ))
    }

    func hold() {
        holds = true
    }

    func release() {
        holds = false
        let waiting = held
        held = []
        waiting.forEach { $0.resume() }
    }

    var rowIDs: [String] {
        controller.notifications.map(\.node.id)
    }

    func load(_ session: NotificationReadSession? = alice) async {
        await controller.load(for: session, readState: readState)
    }

    func markNewest(visible: Set<String>, isActive: Bool = true) async {
        await controller.markNewestAsRead(
            visibleRowIDs: visible,
            isActive: { isActive },
            session: alice,
            readState: readState
        )
    }
}

private func notificationEdges(
    _ ids: [String],
    actors: [String] = [],
    hasMore: Bool = false
) async throws -> [NotificationEdge] {
    let actorEdges = actors.map { #"{"__typename": "Edge", "node": \#(PostJSON.actor($0))}"# }.joined(separator: ",")
    let edges = ids.map { id in
        """
        {"__typename": "AccountNotificationsConnectionEdge", "cursor": "cursor-\(id)", "node":
          {"__typename": "FollowNotification", "id": "\(id)", "uuid": "uuid-\(id)", "created": "2026-01-01T00:00:00Z",
           "actors": {"__typename": "NotificationActorsConnection", "edges": [\(actorEdges)],
                      "pageInfo": {"__typename": "PageInfo", "hasNextPage": \(hasMore)}}}}
        """
    }
    let json = """
    {"viewer": {"__typename": "Account", "id": "alice", "unreadNotificationsCount": 0, "notifications":
      {"__typename": "AccountNotificationsConnection", "edges": [\(edges.joined(separator: ","))],
       "pageInfo": {"__typename": "PageInfo", "hasPreviousPage": false, "hasNextPage": false,
                    "startCursor": null, "endCursor": null}}}}
    """
    let data = try await HackersPub.NotificationsQuery.Data(data: PostJSON.object(json))
    return try #require(data.viewer).notifications.edges
}

@MainActor
@Suite("Notification feed controller")
struct NotificationFeedControllerTests {
    private let server = NotificationServer()

    @Test("BUG-16: a list that is not on screen requests nothing and marks nothing")
    func offScreenListStaysIdle() async throws {
        try await server.answer(["new"], unread: 3)
        await server.controller.listDidChange(session: alice, isActive: false, readState: server.readState)
        #expect(server.requests.isEmpty)

        await server.controller.listDidChange(session: alice, isActive: true, readState: server.readState)
        #expect(server.requests == [nil])
        #expect(server.readState.badgeCount == 3)

        await server.markNewest(visible: ["new"], isActive: false)
        #expect(server.marks.isEmpty)
        await server.markNewest(visible: ["new"])
        #expect(server.marks == ["uuid-new"])
    }

    @Test("BUG-14: a list is brought up to date whenever it appears, and when a push arrives")
    func refreshTriggers() async throws {
        let controller = server.controller
        try await server.answer(["a"])
        await controller.notificationDidArrive()
        #expect(server.requests.isEmpty, "A list that was never shown stays unloaded")

        await controller.listDidChange(session: alice, isActive: true, readState: server.readState)
        #expect(server.rowIDs == ["a"])

        try await server.answer(["push", "a"])
        await controller.notificationDidArrive()
        #expect(server.rowIDs == ["push", "a"])

        // The app goes to the background and returns, or a push opens the tab.
        await controller.listDidChange(session: alice, isActive: false, readState: server.readState)
        try await server.answer(["back", "push", "a"])
        await controller.listDidChange(session: alice, isActive: true, readState: server.readState)
        #expect(server.rowIDs == ["back", "push", "a"])
        #expect(server.requests.count == 3)
    }

    @Test("Only a visible newest row marks notifications as read")
    func marksOnlyWhatTheReaderSees() async throws {
        try await server.answer(["new", "old"])
        await server.load()
        await server.markNewest(visible: ["old"])
        #expect(server.marks.isEmpty)
        await server.markNewest(visible: ["new", "old"])
        await server.markNewest(visible: ["new", "old"])
        #expect(server.marks == ["uuid-new"])
    }

    @Test("UX-5d: a notification goes away when everyone behind it is blocked")
    func blockedActors() async throws {
        func isHidden(_ actors: [String], hasMore: Bool = false) async throws -> Bool {
            let edges = try await notificationEdges(["n"], actors: actors, hasMore: hasMore)
            return try server.controller.isHidden(#require(edges.first).node)
        }
        #expect(try await !isHidden(["bob"]))
        server.relationships.seed(
            ActorRelationshipSnapshot(actorID: "bob", followState: .none, followsViewer: false, viewerBlocks: true),
            generation: server.relationships.beginFetch()
        )
        #expect(try await isHidden(["bob"]))
        #expect(try await !isHidden(["bob", "carol"]))
        #expect(try await !isHidden(["bob"], hasMore: true))
        #expect(try await !isHidden([]))
    }

    @Test("Another account's rows go away even while the list is hidden")
    func accountChange() async throws {
        try await server.answer(["a"])
        await server.load()
        #expect(server.rowIDs == ["a"])
        await server.controller.listDidChange(session: bob, isActive: false, readState: server.readState)
        #expect(server.rowIDs.isEmpty)
        #expect(server.requests == [nil])

        // A page of the wrong account is refused.
        await server.load(bob)
        #expect(server.rowIDs.isEmpty)
        #expect(server.controller.loader.refreshError != nil)
    }

    @Test("A response that arrives after sign-out is dropped")
    func signOutDuringLoad() async throws {
        try await server.answer(["a"], unread: 2)
        server.hold()
        let load = Task { await server.load() }
        await expectEventually { server.requests.count == 1 }
        await server.load(nil)
        server.release()
        await load.value
        await runQueuedMainActorWork()
        #expect(server.rowIDs.isEmpty)
        #expect(server.controller.loadedSession == nil)
    }

    @Test("BUG-9: retry requests the page that failed, not the top")
    func retryRepeatsTheFailedPage() async throws {
        try await server.answer(["a"], end: "a-end")
        await server.load()
        server.controller.loader.lastRowAppeared()
        await expectEventually { server.controller.loader.phase.isPageFailure }
        #expect(server.requests == [nil, "a-end"])
        #expect(server.rowIDs == ["a"])

        try await server.answer(after: "a-end", ["b"])
        server.controller.loader.retry()
        await expectEventually { server.rowIDs == ["a", "b"] }
        #expect(server.requests == [nil, "a-end", "a-end"])
        #expect(server.controller.loader.phase == .exhausted)
    }

    @Test("BUG-15a: reaching the last row during a refresh loads the next page afterwards")
    func demandDuringRefreshIsServed() async throws {
        try await server.answer(["a"], end: "a-end")
        try await server.answer(after: "a-end", ["b"])
        await server.load()
        server.hold()
        let refresh = Task { await server.controller.refresh() }
        await expectEventually { server.requests.count == 2 }
        server.controller.loader.lastRowAppeared()
        server.release()
        await refresh.value
        await expectEventually { server.rowIDs == ["a", "b"] }
        #expect(server.requests == [nil, nil, "a-end"])
    }

    @Test("A refresh keeps loaded rows and opens a gap, which fills in place")
    func gapFill() async throws {
        try await server.answer(["old"], end: "old-end")
        await server.load()
        try await server.answer(["new"], end: "new-end")
        await server.controller.refresh()
        #expect(server.rowIDs == ["new", "old"])
        #expect(server.controller.pendingGapInsertionIndex == 1)

        await server.controller.loadGap()
        #expect(server.controller.gapError != nil)
        #expect(server.controller.pendingGapInsertionIndex == 1)

        try await server.answer(after: "new-end", ["between", "old"], end: "old-end")
        await server.controller.loadGap()
        #expect(server.rowIDs == ["new", "between", "old"])
        #expect(server.controller.gapError == nil)
        #expect(server.controller.pendingGapInsertionIndex == nil)
    }

    @Test("A refresh asked for during another one gets its own response")
    func refreshDuringRefresh() async throws {
        try await server.answer(["a"])
        await server.load()
        server.hold()
        let first = Task { await server.controller.refresh() }
        await expectEventually { server.requests.count == 2 }
        let second = Task.immediate { await server.controller.refresh() }
        server.release()
        await first.value
        await second.value
        #expect(server.requests == [nil, nil, nil])
    }

    @Test(arguments: [
        (true, true, AppTab.notifications, true, true),
        (true, false, .timeline, true, true),
        // The tab's own list exists while the companion shows notifications.
        (true, true, .timeline, true, false),
        (false, true, .notifications, true, false),
        (true, true, .notifications, false, false)
    ])
    func presence(isOnScreen: Bool, isPrimary: Bool, tab: AppTab, isAppActive: Bool, expected: Bool) {
        #expect(NotificationListPresence.isActive(
            isOnScreen: isOnScreen,
            isPrimary: isPrimary,
            currentTab: tab,
            isAppActive: isAppActive
        ) == expected)
    }

    @Test("BUG-16: the mounted view loads and marks as read only once it is really shown")
    func mountedViewWaitsUntilItIsShown() async throws {
        try await server.answer(["new", "old"], unread: 2)
        let mounted = try await MountedNotifications(server: server)
        defer { mounted.dismantle() }

        // The tab bar builds this view while the timeline is selected.
        try await Task.sleep(for: .milliseconds(500))
        #expect(server.requests.isEmpty)
        #expect(server.marks.isEmpty)

        mounted.show()
        await expectEventually { !server.marks.isEmpty }
        #expect(server.requests == [nil])
        #expect(server.marks == ["uuid-new"])
    }
}

private extension PagedLoader.Phase {
    var isPageFailure: Bool {
        if case .failed(.after, _) = self { true } else { false }
    }
}

@Observable
@MainActor
private final class Visibility {
    var isOnScreen = false
}

private struct NotificationsHarness: View {
    let controller: NotificationFeedController
    let visibility: Visibility

    var body: some View {
        NotificationsView(controller: controller, presentation: .primary, isOnScreen: visibility.isOnScreen)
    }
}

@MainActor
private final class MountedNotifications {
    private let visibility = Visibility()
    private let navigation = NavigationCoordinator()
    private let window: UIWindow

    init(server: NotificationServer) async throws {
        guard let defaults = UserDefaults(suiteName: "NotificationFeedControllerTests") else {
            throw CocoaError(.featureUnsupported)
        }
        let auth = AuthManager(
            client: StubNetworkTransport([HackersPub.ViewerQuery.operationName: [.data(viewerJSON)]]).makeClient(),
            sessionCredentialStore: TestSessionCredentialStore(values: ["sessionToken": "token"]),
            sessionInvalidationStore: UserDefaultsSessionInvalidationStore(
                defaults: defaults,
                markerIDKey: "id",
                markerFingerprintKey: "fingerprint",
                legacyPendingKey: "pending"
            )
        )
        await auth.loadSession()
        try #require(currentNotificationReadSession(for: auth) == alice)

        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        navigation.setCurrentTab(.timeline)
        window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(
            rootView: NotificationsHarness(controller: server.controller, visibility: visibility)
                .environment(auth)
                .environment(navigation)
                .environment(server.readState)
                .environment(ExternalURLRouter())
                .environmentObject(FontSettingsManager.shared)
                .environment(\.scenePhase, .active)
        )
        window.makeKeyAndVisible()
    }

    func show() {
        navigation.setCurrentTab(.notifications)
        visibility.isOnScreen = true
    }

    func dismantle() {
        window.rootViewController = nil
        window.isHidden = true
    }
}

private let viewerJSON = """
{"viewer": {"__typename": "Account", "id": "alice", "uuid": "8a68d305-54a1-4d17-b7cd-73428d8fa947",
  "emails": null, "username": "alice", "name": "Alice", "bio": "", "avatarMediumId": null,
  "defaultNoteVisibility": "PUBLIC", "defaultQuotePolicy": "EVERYONE", "handle": "@alice@example.invalid", "links": [],
  "actor": {"__typename": "Actor", "id": "actor-alice", "name": "Alice", "rawName": "Alice",
            "handle": "@alice@example.invalid", "avatarUrl": "https://example.invalid/a.png"}}}
"""
