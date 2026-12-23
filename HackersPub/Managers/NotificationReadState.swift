@preconcurrency import Apollo
import ApolloAPI
import Foundation

struct NotificationReadSession: Hashable {
    let accountID: String
    let sessionToken: String
}

@MainActor
func currentNotificationReadSession(for authManager: AuthManager) -> NotificationReadSession? {
    guard authManager.isAuthenticated,
          let accountID = authManager.accountIdentity?.id,
          let sessionToken = authManager.sessionToken
    else {
        return nil
    }

    return NotificationReadSession(accountID: accountID, sessionToken: sessionToken)
}

struct NotificationUnreadRequest: Equatable {
    fileprivate let session: NotificationReadSession
    fileprivate let epoch: Int
    fileprivate let generation: Int
}

enum NotificationReadMarkOutcome: Equatable {
    case marked
    case failed(String)
    case ignored
}

struct NotificationReadPresentation: Equatable {
    let badgeCount: Int
    let readErrorMessage: String?
    let isMarking: Bool

    var showsReadRetry: Bool {
        readErrorMessage != nil
    }
}

typealias NotificationReadMarker = @MainActor (String) async throws -> Void
typealias NotificationUnreadCountFetcher = @MainActor (NotificationReadSession) async throws -> Int

private struct NotificationReadBoundary: Hashable {
    let session: NotificationReadSession
    let notificationUUID: String
    /// A notification that gains activity keeps its UUID and gets a new date.
    let created: String
}

@Observable
@MainActor
final class NotificationReadState {
    private static let completedBoundaryLimit = 128

    private(set) var unreadCount: Int?
    private(set) var markReadErrorMessage: String?
    /// Invoked right before fetching the post-mark unread count so listeners can snapshot state
    /// (such as delivered notification IDs). The returned closure runs with the server-confirmed
    /// unread count only when that mark-as-read succeeds.
    @ObservationIgnored var beginMarkedRead: (@MainActor () async -> (@MainActor (Int) -> Void))?
    private let markOperation: NotificationReadMarker
    private let fetchUnreadCountOperation: NotificationUnreadCountFetcher
    private var activeSession: NotificationReadSession?
    private var unreadEpoch = 0
    private var newestRequestGeneration = 0
    private var processingID: UUID?
    private var pendingBoundary: NotificationReadBoundary?
    /// Whether a list still shows the pending boundary. Several windows can show it.
    private var pendingIsDisplayed: @MainActor () -> Bool = { false }
    private var inFlightBoundary: NotificationReadBoundary?
    private var completedBoundaries: Set<NotificationReadBoundary> = []
    private var completedBoundaryOrder: [NotificationReadBoundary] = []

    init(
        mark: NotificationReadMarker? = nil,
        fetchUnreadCount: NotificationUnreadCountFetcher? = nil
    ) {
        markOperation = mark ?? { notificationUUID in
            try await markNotificationsAsRead(upTo: notificationUUID)
        }
        fetchUnreadCountOperation = fetchUnreadCount ?? { session in
            try await fetchNotificationUnreadCount(for: session)
        }
    }

    var badgeCount: Int {
        max(0, unreadCount ?? 0)
    }

    var isMarkingNotificationsRead: Bool {
        processingID != nil
    }

    var presentation: NotificationReadPresentation {
        NotificationReadPresentation(
            badgeCount: badgeCount,
            readErrorMessage: markReadErrorMessage,
            isMarking: isMarkingNotificationsRead
        )
    }

    func beginUnreadRequest(for session: NotificationReadSession?) -> NotificationUnreadRequest? {
        activate(session)
        guard let session, !Task.isCancelled else { return nil }

        newestRequestGeneration += 1
        return NotificationUnreadRequest(
            session: session,
            epoch: unreadEpoch,
            generation: newestRequestGeneration
        )
    }

    @discardableResult
    func applyUnreadCount(_ count: Int, for request: NotificationUnreadRequest) -> Bool {
        guard isCurrent(request) else { return false }
        unreadCount = max(0, count)
        return true
    }

    func refreshUnreadCount(for session: NotificationReadSession?) async {
        guard let request = beginUnreadRequest(for: session) else { return }

        do {
            let count = try await fetchUnreadCountOperation(request.session)
            _ = applyUnreadCount(count, for: request)
        } catch {
            // Keep the last server-confirmed badge value until a later refresh succeeds.
        }
    }

    /// Marks everything up to a displayed notification as read. A mark can wait
    /// behind another one, so `isDisplayed` is asked right before it is sent; a
    /// list that has gone away withdraws its mark.
    func markDisplayedNotificationsAsRead(
        upTo notificationUUID: String,
        created: String,
        for session: NotificationReadSession?,
        isDisplayed: @escaping @MainActor () -> Bool = { true }
    ) async -> NotificationReadMarkOutcome {
        activate(session)
        guard let session, !Task.isCancelled else { return .ignored }

        let boundary = NotificationReadBoundary(
            session: session,
            notificationUUID: notificationUUID,
            created: created
        )
        // swiftlint:disable opening_brace
        if pendingBoundary == boundary {
            let isDisplayedElsewhere = pendingIsDisplayed
            pendingIsDisplayed = { isDisplayed() || isDisplayedElsewhere() }
        } else if !completedBoundaries.contains(boundary),
                  inFlightBoundary != boundary
        {
            // Notification connections are newest-first. While an older boundary
            // is in flight, the latest visible boundary supersedes older pending work.
            pendingBoundary = boundary
            pendingIsDisplayed = isDisplayed
        }
        // swiftlint:enable opening_brace

        guard processingID == nil, pendingBoundary == boundary else { return .ignored }

        let processingID = UUID()
        self.processingID = processingID
        return await processPendingBoundaries(processingID: processingID)
    }

    private func activate(_ session: NotificationReadSession?) {
        guard activeSession != session else { return }

        activeSession = session
        unreadCount = nil
        markReadErrorMessage = nil
        unreadEpoch += 1
        newestRequestGeneration = 0
        processingID = nil
        pendingBoundary = nil
        inFlightBoundary = nil
        completedBoundaries.removeAll()
        completedBoundaryOrder.removeAll()
    }

    private func isCurrent(_ request: NotificationUnreadRequest) -> Bool {
        !Task.isCancelled
            && activeSession == request.session
            && unreadEpoch == request.epoch
            && newestRequestGeneration == request.generation
            && processingID == nil
    }

    // Splitting this transition risks changing cancellation and session-ownership ordering.
    // swiftlint:disable:next function_body_length
    private func processPendingBoundaries(processingID: UUID) async -> NotificationReadMarkOutcome {
        var latestOutcome: NotificationReadMarkOutcome = .ignored

        // swiftlint:disable opening_brace
        while self.processingID == processingID,
              let boundary = pendingBoundary,
              boundary.session == activeSession
        {
            pendingBoundary = nil
            guard pendingIsDisplayed() else { break }
            inFlightBoundary = boundary
            unreadEpoch += 1

            do {
                // Never marks another account's notifications after a switch.
                let binding = AuthRequestCredentialBinding(sessionToken: boundary.session.sessionToken)
                try await AuthRequestCredentialBinding.$current.withValue(binding) {
                    try await markOperation(boundary.notificationUUID)
                }
                guard isCurrentProcessing(
                    processingID: processingID,
                    boundary: boundary
                ) else {
                    abandonProcessingIfOwned(processingID: processingID, boundary: boundary)
                    return .ignored
                }

                let completeMarkedRead = await beginMarkedRead?()
                guard isCurrentProcessing(
                    processingID: processingID,
                    boundary: boundary
                ) else {
                    abandonProcessingIfOwned(processingID: processingID, boundary: boundary)
                    return .ignored
                }

                unreadEpoch += 1
                let count = try await fetchUnreadCountOperation(boundary.session)
                guard isCurrentProcessing(
                    processingID: processingID,
                    boundary: boundary
                ) else {
                    abandonProcessingIfOwned(processingID: processingID, boundary: boundary)
                    return .ignored
                }

                unreadCount = max(0, count)
                markReadErrorMessage = nil
                recordCompleted(boundary)
                inFlightBoundary = nil
                unreadEpoch += 1
                latestOutcome = .marked
                completeMarkedRead?(max(0, count))
            } catch is CancellationError {
                abandonProcessingIfOwned(processingID: processingID, boundary: boundary)
                return .ignored
            } catch {
                guard !Task.isCancelled else {
                    abandonProcessingIfOwned(processingID: processingID, boundary: boundary)
                    return .ignored
                }
                guard isCurrentProcessing(
                    processingID: processingID,
                    boundary: boundary,
                    requiresActiveTask: false
                ) else {
                    abandonProcessingIfOwned(processingID: processingID, boundary: boundary)
                    return .ignored
                }

                let message = UserFacingErrorMapper.map(error, context: .notifications).localizedDescription
                markReadErrorMessage = message
                inFlightBoundary = nil
                self.processingID = nil
                unreadEpoch += 1
                return .failed(message)
            }
        }
        // swiftlint:enable opening_brace

        if self.processingID == processingID {
            self.processingID = nil
            inFlightBoundary = nil
        }
        return latestOutcome
    }

    private func isCurrentProcessing(
        processingID: UUID,
        boundary: NotificationReadBoundary,
        requiresActiveTask: Bool = true
    ) -> Bool {
        (!requiresActiveTask || !Task.isCancelled)
            && self.processingID == processingID
            && activeSession == boundary.session
            && inFlightBoundary == boundary
    }

    private func abandonProcessingIfOwned(
        processingID: UUID,
        boundary: NotificationReadBoundary
    ) {
        guard self.processingID == processingID else { return }
        if inFlightBoundary == boundary {
            inFlightBoundary = nil
        }
        self.processingID = nil
        unreadEpoch += 1
    }

    private func recordCompleted(_ boundary: NotificationReadBoundary) {
        guard completedBoundaries.insert(boundary).inserted else { return }
        completedBoundaryOrder.append(boundary)

        if completedBoundaryOrder.count > Self.completedBoundaryLimit {
            let expiredBoundary = completedBoundaryOrder.removeFirst()
            completedBoundaries.remove(expiredBoundary)
        }
    }
}

func fetchNotificationUnreadCount(for session: NotificationReadSession) async throws -> Int {
    let response = try await apolloClient.fetch(
        query: HackersPub.NotificationUnreadCountQuery(),
        cachePolicy: .networkOnly
    )

    if let errors = response.errors, !errors.isEmpty {
        throw ServiceResponseError.graphQL(errors)
    }
    guard let viewer = response.data?.viewer else {
        throw ServiceResponseError.notAuthenticated
    }
    guard viewer.id == session.accountID else {
        throw ServiceResponseError.unexpectedResponse
    }
    return viewer.unreadNotificationsCount
}

func markNotificationsAsRead(upTo notificationUUID: String) async throws {
    let response = try await apolloClient.perform(
        mutation: HackersPub.MarkNotificationsAsReadMutation(upTo: .some(notificationUUID))
    )

    if let errors = response.errors, !errors.isEmpty {
        throw ServiceResponseError.graphQL(errors)
    }
    guard response.data?.markNotificationsAsRead != nil else {
        throw ServiceResponseError.unexpectedResponse
    }
}
