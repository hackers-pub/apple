import Apollo
import Foundation
import Observation

/// Whether one of the two notification lists, the tab or the iPad companion
/// column, is what the reader is looking at. Both share one controller, and
/// SwiftUI also builds the tab while another tab is selected.
enum NotificationListPresence {
    static func isActive(
        isOnScreen: Bool,
        isPrimary: Bool,
        currentTab: AppTab,
        isAppActive: Bool
    ) -> Bool {
        isOnScreen && isAppActive && isPrimary == (currentTab == .notifications)
    }
}

/// The notification list of the signed-in account.
@MainActor
@Observable
final class NotificationFeedController {
    private struct Owner {
        let session: NotificationReadSession
        let readState: NotificationReadState
    }

    private var feedState = NotificationFeedState<NotificationEdge>(id: { $0.node.id })
    private(set) var gapError: UserFacingError?
    /// The invitations that the list's account can accept.
    private(set) var invitations: NotificationInvitations?
    @ObservationIgnored private var owner: Owner?
    @ObservationIgnored private let relationships: ActorRelationshipCoordinator
    @ObservationIgnored private let fetchPage: NotificationsPageFetcher
    @ObservationIgnored private(set) lazy var loader = PagedLoader<String>(context: .notifications) {
        [weak self] request in
        guard let self else { throw CancellationError() }
        return try await loadPage(request)
    }

    init(
        relationships: ActorRelationshipCoordinator = .shared,
        fetchPage: @escaping NotificationsPageFetcher = fetchNotificationsPage
    ) {
        self.relationships = relationships
        self.fetchPage = fetchPage
    }

    var loadedSession: NotificationReadSession? {
        owner?.session
    }

    var notifications: [NotificationEdge] {
        feedState.items
    }

    /// Whether everyone behind a notification is blocked. One that also names
    /// other people, or more than the server listed, stays.
    func isHidden(_ notification: NotificationItem) -> Bool {
        let blocked = relationships.blockedActorIDs
        let actors = notification.actors
        return !blocked.isEmpty && !actors.edges.isEmpty && !actors.pageInfo.hasNextPage
            && actors.edges.allSatisfy { blocked.contains($0.node.id) }
    }

    /// Changes with a new first row and when the first row gains activity, which
    /// keeps its identity and only moves its date.
    var newestActivity: [String]? {
        notifications.first.map { [$0.node.uuid, $0.node.created] }
    }

    var pendingGapInsertionIndex: Int? {
        feedState.pendingGapInsertionIndex
    }

    var isGapLoading: Bool {
        feedState.isGapLoading
    }

    /// Call when the session changes and when a list appears or disappears, which
    /// includes the app becoming active. A list that appears is brought up to
    /// date. A list that is not on screen drops another account's rows but requests
    /// nothing: the unread badge has its own request.
    func listDidChange(
        session: NotificationReadSession?,
        isActive: Bool,
        readState: NotificationReadState
    ) async {
        if loadedSession != session {
            reset()
        }
        guard isActive else { return }
        if loadedSession == nil {
            await load(for: session, readState: readState)
        } else {
            await loader.refresh()
        }
    }

    /// Loads the first page once per session.
    func load(
        for session: NotificationReadSession?,
        readState: NotificationReadState
    ) async {
        guard loadedSession != session else { return }
        reset()
        guard let session else { return }
        owner = Owner(session: session, readState: readState)
        invitations = NotificationInvitations(session: session)
        await loader.refresh()
    }

    func refresh() async {
        guard owner != nil else { return }
        if loader.phase == .loading(.first) {
            // That response may predate what this refresh is for.
            await loader.refresh()
        }
        await loader.refresh()
    }

    /// Call when a push for the signed-in account arrives while the app is open. A
    /// list that was never shown stays unloaded; it loads when it appears.
    func notificationDidArrive() async {
        await refresh()
    }

    func loadGap() async {
        guard let owner, let request = feedState.beginGapRequest() else { return }
        gapError = nil
        let unread = owner.readState.beginUnreadRequest(for: owner.session)
        do {
            let response = try await fetchPage(request.cursor, .networkOnly)
            guard response.accountID == owner.session.accountID else {
                throw ServiceResponseError.unexpectedResponse
            }
            if feedState.finishGap(request, with: response.page), let unread {
                owner.readState.applyUnreadCount(response.unreadCount, for: unread)
            }
        } catch {
            guard feedState.finishGap(request, with: nil),
                  !UserFacingErrorMapper.isCancellation(error)
            else { return }
            gapError = UserFacingErrorMapper.map(error, context: .notifications)
        }
    }

    /// Marks everything up to the newest notification as read, if the reader can
    /// see that notification. The server order is newest first, so the first row
    /// is the only safe boundary. `isActive` is asked again before a mark that had
    /// to wait is sent.
    func markNewestAsRead(
        visibleRowIDs: Set<String>,
        isActive: @escaping @MainActor () -> Bool,
        session: NotificationReadSession?,
        readState: NotificationReadState
    ) async {
        guard isActive(),
              let session, session == loadedSession,
              let newest = notifications.first?.node,
              visibleRowIDs.contains(newest.id)
        else { return }
        // A cancelled view task must not abandon a mark that was already sent.
        await Task {
            _ = await readState.markDisplayedNotificationsAsRead(
                upTo: newest.uuid,
                created: newest.created,
                for: session,
                isDisplayed: isActive
            )
        }.value
    }

    private func reset() {
        owner = nil
        invitations = nil
        gapError = nil
        feedState.reset()
        loader.reset()
    }

    private func loadPage(_ request: PageRequest<String>) async throws -> PageResult<String> {
        guard let owner else { throw CancellationError() }
        let cursor: String? = if case let .after(cursor) = request { cursor } else { nil }
        let unread = owner.readState.beginUnreadRequest(for: owner.session)
        let response = try await fetchPage(cursor, loader.hasLoaded ? .networkOnly : .networkFirst)
        guard response.accountID == owner.session.accountID else {
            throw ServiceResponseError.unexpectedResponse
        }

        let applyUnreadCount = {
            if let unread {
                owner.readState.applyUnreadCount(response.unreadCount, for: unread)
            }
        }
        switch request {
        case .first:
            // The state merges in `apply`, so the continuation is computed on a copy.
            var merged = feedState
            let continuation = merged.applyLatest(response.page)
            return PageResult(continuation: continuation) { [weak self] in
                applyUnreadCount()
                guard let self else { return .init(inserted: 0, total: 0) }
                let previousCount = notifications.count
                _ = feedState.applyLatest(response.page)
                gapError = nil
                return .init(inserted: max(0, notifications.count - previousCount), total: notifications.count)
            }
        case .after:
            return PageResult(next: response.page.endCursor, hasMore: response.page.hasNextPage) { [weak self] in
                applyUnreadCount()
                guard let self else { return .init(inserted: 0, total: 0) }
                let inserted = feedState.appendOlder(response.page)
                return .init(inserted: inserted, total: notifications.count)
            }
        }
    }
}
