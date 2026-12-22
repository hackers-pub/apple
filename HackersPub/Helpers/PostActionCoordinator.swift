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
@MainActor
final class PostActionCoordinator {
    private let store: PostInteractionStore
    private let service: any PostActionServicing
    private var lastRequests: [String: (id: UInt64, task: Task<Void, Never>)] = [:]
    private var lastRequestID: UInt64 = 0
    private var deletions: [String: Task<Result<Void, UserFacingError>, Never>] = [:]
    private var votes: [String: Task<Result<PollSnapshot, UserFacingError>, Never>] = [:]

    init(store: PostInteractionStore, service: any PostActionServicing) {
        self.store = store
        self.service = service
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
        // The server knows a reaction by the exact emoji it was added with.
        let reaction = switch reaction {
        case let .unicode(emoji):
            ReactionIdentity.unicode(
                ReactionGroupIndex.mutationEmoji(for: emoji, in: entry.reactionGroups ?? [])
            )
        case .custom:
            reaction
        }
        return await perform(.reaction(reaction, active: active), on: postID, queue: reaction.key) { [service] in
            try await service.setReaction(reaction, active: active, postID: postID)
        }
    }

    /// Marks the post deleted only after the server confirms, so that a failure
    /// does not make rows vanish and return.
    func delete(postID: String) async -> Result<Void, UserFacingError> {
        if let deletion = deletions[postID] {
            return await deletion.value
        }
        let session = store.session
        let deletion = Task {
            defer { deletions[postID] = nil }
            do {
                try await service.delete(postID: postID)
            } catch {
                return Result<Void, UserFacingError>.failure(Self.map(error))
            }
            if store.session == session, let ticket = store.begin(.delete, on: postID) {
                store.commit(ticket, server: nil)
            }
            return .success(())
        }
        deletions[postID] = deletion
        return await deletion.value
    }

    /// Shows the vote only after the server confirms, because it is final.
    func vote(questionID: String, optionIndices: [Int]) async -> Result<PollSnapshot, UserFacingError> {
        let indices = Set(optionIndices).sorted()
        guard !indices.isEmpty else { return .failure(Self.error(.invalidInput(field: nil))) }
        if let vote = votes[questionID] {
            return await vote.value
        }
        let session = store.session
        let vote = Task {
            defer { votes[questionID] = nil }
            do {
                let poll = try await service.vote(questionID: questionID, optionIndices: indices)
                if store.session == session,
                   let ticket = store.begin(.vote(optionIndices: indices), on: questionID) {
                    store.commit(ticket, server: PostInteractionServerState(poll: poll))
                }
                return Result<PollSnapshot, UserFacingError>.success(poll)
            } catch {
                return .failure(Self.map(error))
            }
        }
        votes[questionID] = vote
        return await vote.value
    }

    private func perform(
        _ change: PostInteractionChange,
        on postID: String,
        queue: String,
        send: @escaping @Sendable () async throws -> PostInteractionServerState?
    ) async -> Result<Void, UserFacingError> {
        guard let ticket = store.begin(change, on: postID) else { return .failure(Self.error(.unknown)) }

        let queueID = postID + "|" + queue
        let previous = lastRequests[queueID]?.task
        lastRequestID += 1
        let id = lastRequestID
        let request = Task {
            await previous?.value
            let result = await self.send(ticket, using: send)
            if lastRequests[queueID]?.id == id {
                lastRequests[queueID] = nil
            }
            return result
        }
        lastRequests[queueID] = (id, Task { _ = await request.value })
        return await request.value
    }

    private func send(
        _ ticket: PostInteractionTicket,
        using send: @Sendable () async throws -> PostInteractionServerState?
    ) async -> Result<Void, UserFacingError> {
        // Never send a change made by an account that has signed out.
        guard store.isValid(ticket) else { return .failure(Self.error(.signedOut)) }
        let sentAt = store.beginFetch()
        do {
            let state = try await send()
            store.commit(ticket, server: state, sentAt: sentAt)
            return .success(())
        } catch {
            store.rollback(ticket)
            return .failure(Self.map(error))
        }
    }

    private static func map(_ error: any Error) -> UserFacingError {
        UserFacingErrorMapper.map(error, context: .postAction)
    }

    private static func error(_ category: UserFacingError.Category) -> UserFacingError {
        UserFacingError(category: category, context: .postAction)
    }
}
