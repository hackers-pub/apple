import Foundation

struct PostReactionInfoRequest: Equatable {
    let targetPostID: String
    let targetGeneration: Int
    let stateRevision: Int
    let requestID: Int
}

struct PostReactionMutationAttempt: Equatable {
    let targetPostID: String
    let targetGeneration: Int
    let mutationID: Int
}

enum PostReactionMutationOutcome: Equatable {
    case success
    case cancelled
    case failure
}

enum PostReactionMutationCompletion: Equatable {
    case ignore
    case synchronize
    case rollbackWithoutError
    case rollbackWithError
}

struct PostReactionRequestCoordinator: Equatable {
    private(set) var targetPostID: String
    private var targetGeneration = 0
    private var stateRevision = 0
    private var nextRequestID = 0
    private var latestMutationID = 0
    /// The mutation still awaiting `finish` for the current target generation. While it is set,
    /// no reaction-info read may commit: the server has not yet seen the optimistic change, so any
    /// read would overwrite it. Reconciliation happens through a fresh read after `finish`.
    private var inFlightMutationID: Int?

    init(targetPostID: String) {
        self.targetPostID = targetPostID
    }

    mutating func setTargetPostID(_ postID: String) {
        guard postID != targetPostID else { return }
        targetPostID = postID
        targetGeneration += 1
        stateRevision += 1
        inFlightMutationID = nil
    }

    mutating func reset(targetPostID: String) {
        self.targetPostID = targetPostID
        targetGeneration += 1
        stateRevision += 1
        nextRequestID += 1
        latestMutationID += 1
        inFlightMutationID = nil
    }

    mutating func beginInfoLoad() -> PostReactionInfoRequest? {
        nextRequestID += 1
        return PostReactionInfoRequest(
            targetPostID: targetPostID,
            targetGeneration: targetGeneration,
            stateRevision: stateRevision,
            requestID: nextRequestID
        )
    }

    mutating func beginMutation() -> PostReactionMutationAttempt? {
        // One mutation per target generation at a time, so the fence covers every outstanding one.
        guard inFlightMutationID == nil else { return nil }
        latestMutationID += 1
        stateRevision += 1
        inFlightMutationID = latestMutationID
        return PostReactionMutationAttempt(
            targetPostID: targetPostID,
            targetGeneration: targetGeneration,
            mutationID: latestMutationID
        )
    }

    func shouldApply(_ request: PostReactionInfoRequest) -> Bool {
        inFlightMutationID == nil
            && isCurrentInfoRequest(request)
            && request.stateRevision == stateRevision
    }

    func isCurrentInfoRequest(_ request: PostReactionInfoRequest) -> Bool {
        request.targetPostID == targetPostID
            && request.targetGeneration == targetGeneration
            && request.requestID == nextRequestID
    }

    mutating func finish(
        _ attempt: PostReactionMutationAttempt,
        outcome: PostReactionMutationOutcome
    ) -> PostReactionMutationCompletion {
        guard attempt.targetPostID == targetPostID,
              attempt.targetGeneration == targetGeneration,
              attempt.mutationID == latestMutationID
        else {
            return .ignore
        }
        inFlightMutationID = nil

        switch outcome {
        case .success:
            stateRevision += 1
            return .synchronize
        case .cancelled:
            stateRevision += 1
            return .rollbackWithoutError
        case .failure:
            stateRevision += 1
            return .rollbackWithError
        }
    }
}
