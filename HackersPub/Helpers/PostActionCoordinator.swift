import Foundation

/// Sends post mutations. An adapter throws transport errors unchanged and
/// `ServiceResponseError` for anything the server refused.
protocol PostActionServicing: Sendable {
    func setShared(_ isShared: Bool, postID: String) async throws -> PostInteractionServerState?
    func setBookmarked(_ isBookmarked: Bool, postID: String) async throws -> PostInteractionServerState?
    func setReaction(
        _ reaction: ReactionIdentity,
        active: Bool,
        postID: String
    ) async throws -> PostInteractionServerState?
    func delete(postID: String) async throws
    /// Returns the poll as the server now has it. If the viewer had already
    /// voted, that is the original vote.
    func vote(questionID: String, optionIndices: [Int]) async throws -> PollSnapshot
}

/// Runs post actions for every screen. Post IDs are interaction IDs: for a
/// boost, the original post's.
///
/// Requests for the same post and kind run one after another in tap order.
/// They outlive a cancelled caller, because a row that scrolls away must not
/// abandon a change that is already on screen.
///
/// An action belongs to the account that was signed in when it was called. Call
/// it without a suspension after the person acts, for example from
/// `Task.immediate`. It is never sent for another account, and its result is
/// `signedOut` once the store was reset.
@MainActor
final class PostActionCoordinator {
    /// Without the session, a new account would join what the previous one started.
    private struct RequestKey: Hashable {
        let session: UInt64
        let id: String
    }

    private let store: PostInteractionStore
    private let service: any PostActionServicing
    private let currentBinding: @MainActor () -> AuthRequestCredentialBinding
    private var lastRequests: [RequestKey: (id: UInt64, task: Task<Void, Never>)] = [:]
    private var lastRequestID: UInt64 = 0
    private var deletions: [RequestKey: Task<Result<Void, UserFacingError>, Never>] = [:]
    private var votes: [RequestKey: Task<Result<PollSnapshot, UserFacingError>, Never>] = [:]

    init(
        store: PostInteractionStore,
        service: any PostActionServicing,
        currentBinding: @escaping @MainActor () -> AuthRequestCredentialBinding = { .currentSession() }
    ) {
        self.store = store
        self.service = service
        self.currentBinding = currentBinding
    }

    func toggleShare(postID: String) async -> Result<Void, UserFacingError> {
        guard let entry = store.entry(forID: postID) else { return .failure(Self.error(.unknown)) }
        let isShared = !entry.viewerHasShared
        return await perform(.share(isShared), on: postID, queue: "share") { [service] in
            try await service.setShared(isShared, postID: postID)
        }
    }

    func toggleBookmark(postID: String) async -> Result<Void, UserFacingError> {
        guard let entry = store.entry(forID: postID) else { return .failure(Self.error(.unknown)) }
        let isBookmarked = !entry.viewerHasBookmarked
        return await perform(.bookmark(isBookmarked), on: postID, queue: "bookmark") { [service] in
            try await service.setBookmarked(isBookmarked, postID: postID)
        }
    }

    func setReaction(
        _ reaction: ReactionIdentity,
        on postID: String,
        active: Bool
    ) async -> Result<Void, UserFacingError> {
        guard let entry = store.entry(forID: postID) else { return .failure(Self.error(.unknown)) }
        // The server accepts new reactions only in the picker's spelling, but
        // removes one only by the exact emoji it was added with.
        let reaction = switch reaction {
        case let .unicode(emoji) where !active:
            ReactionIdentity.unicode(
                ReactionGroupIndex.mutationEmoji(for: emoji, in: entry.reactionGroups ?? [])
            )
        case .unicode, .custom:
            reaction
        }
        return await perform(.reaction(reaction, active: active), on: postID, queue: reaction.key) { [service] in
            try await service.setReaction(reaction, active: active, postID: postID)
        }
    }

    /// Marks the post deleted only after the server confirms, so that a failure
    /// does not make rows vanish and return.
    func delete(postID: String) async -> Result<Void, UserFacingError> {
        let key = RequestKey(session: store.session, id: postID)
        if let deletion = deletions[key] {
            return await deletion.value
        }
        let binding = currentBinding()
        let deletion = Task {
            defer { deletions[key] = nil }
            let result = await send(in: key.session, as: binding) { [service] in
                try await service.delete(postID: postID)
            }
            if case .success = result, let ticket = store.begin(.delete, on: postID) {
                store.commit(ticket, server: nil)
            }
            return result
        }
        deletions[key] = deletion
        return await deletion.value
    }

    /// Shows the vote only after the server confirms, because it is final.
    func vote(questionID: String, optionIndices: [Int]) async -> Result<PollSnapshot, UserFacingError> {
        let indices = Set(optionIndices).sorted()
        guard !indices.isEmpty else { return .failure(Self.error(.invalidInput(field: nil))) }
        let key = RequestKey(session: store.session, id: questionID)
        if let vote = votes[key] {
            return await vote.value
        }
        let binding = currentBinding()
        let vote = Task {
            defer { votes[key] = nil }
            let result = await send(in: key.session, as: binding) { [service] in
                try await service.vote(questionID: questionID, optionIndices: indices)
            }
            if case let .success(poll) = result,
               let ticket = store.begin(.vote(optionIndices: indices), on: questionID) {
                store.commit(ticket, server: PostInteractionServerState(poll: poll))
            }
            return result
        }
        votes[key] = vote
        return await vote.value
    }

    private func perform(
        _ change: PostInteractionChange,
        on postID: String,
        queue: String,
        send: @escaping @Sendable () async throws -> PostInteractionServerState?
    ) async -> Result<Void, UserFacingError> {
        guard let ticket = store.begin(change, on: postID) else { return .failure(Self.error(.unknown)) }

        let binding = currentBinding()
        let key = RequestKey(session: store.session, id: postID + "|" + queue)
        let previous = lastRequests[key]?.task
        lastRequestID += 1
        let id = lastRequestID
        let request = Task {
            await previous?.value
            let sentAt = store.beginFetch()
            let result = await self.send(in: key.session, as: binding, send)
            switch result {
            case let .success(state): store.commit(ticket, server: state, sentAt: sentAt)
            case .failure: store.rollback(ticket)
            }
            if lastRequests[key]?.id == id {
                lastRequests[key] = nil
            }
            return result.map { _ in }
        }
        lastRequests[key] = (id, Task { _ = await request.value })
        return await request.value
    }

    /// Sends one request for the account that asked for it.
    private func send<Response: Sendable>(
        in session: UInt64,
        as binding: AuthRequestCredentialBinding,
        _ request: @Sendable () async throws -> Response
    ) async -> Result<Response, UserFacingError> {
        guard store.session == session else { return .failure(Self.error(.signedOut)) }
        let result: Result<Response, UserFacingError>
        do {
            result = try await .success(
                AuthRequestCredentialBinding.$current.withValue(binding, operation: request)
            )
        } catch {
            result = .failure(Self.map(error))
        }
        return store.session == session ? result : .failure(Self.error(.signedOut))
    }

    private static func map(_ error: any Error) -> UserFacingError {
        UserFacingErrorMapper.map(error, context: .postAction)
    }

    private static func error(_ category: UserFacingError.Category) -> UserFacingError {
        UserFacingError(category: category, context: .postAction)
    }
}
