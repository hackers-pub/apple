import Foundation
import Observation

enum ViewerFollowState: Equatable, Sendable {
    case none, pending, accepted
}

enum RelationshipAction: Equatable, Sendable {
    case follow, cancelRequest, unfollow, block, unblock, removeFollower
}

struct ActorRelationshipSnapshot: Equatable, Sendable {
    let actorID: String
    var followState: ViewerFollowState
    var followsViewer: Bool
    var viewerBlocks: Bool

    var primaryAction: RelationshipAction {
        if viewerBlocks {
            return .unblock
        }
        return switch followState {
        case .none: .follow
        case .pending: .cancelRequest
        case .accepted: .unfollow
        }
    }
}

/// Sends relationship mutations. An adapter throws transport errors unchanged
/// and `ServiceResponseError` for anything the server refused.
protocol ActorRelationshipServicing: Sendable {
    /// Returns the relationship that the server reported with the action's result.
    func perform(_ action: RelationshipAction, actorID: String) async throws -> ActorRelationshipSnapshot
}

/// One actor's relationship, shared by every view that shows it.
@MainActor
@Observable
final class ActorRelationshipEntry {
    fileprivate(set) var snapshot: ActorRelationshipSnapshot
    fileprivate(set) var isPerformingAction = false

    @ObservationIgnored fileprivate var seededAt: UInt64
    @ObservationIgnored fileprivate var committedAt: UInt64 = 0

    fileprivate init(snapshot: ActorRelationshipSnapshot, generation: UInt64) {
        self.snapshot = snapshot
        seededAt = generation
    }

    fileprivate func seed(_ newSnapshot: ActorRelationshipSnapshot, generation: UInt64) {
        guard generation >= seededAt, generation > committedAt else { return }
        seededAt = generation
        update(newSnapshot)
    }

    fileprivate func commit(_ newSnapshot: ActorRelationshipSnapshot, at time: UInt64) {
        committedAt = time
        update(newSnapshot)
    }

    private func update(_ newSnapshot: ActorRelationshipSnapshot) {
        if snapshot != newSnapshot {
            snapshot = newSnapshot
        }
    }
}

/// Runs follow and block actions for every screen. Actions on one actor run one
/// after another, and repeating the newest one joins it.
@MainActor
final class ActorRelationshipCoordinator {
    private struct Request {
        let id: UInt64
        let action: RelationshipAction
        let task: Task<Result<ActorRelationshipSnapshot, UserFacingError>, Never>
    }

    private let service: any ActorRelationshipServicing
    private var entries: [String: ActorRelationshipEntry] = [:]
    private var newestRequests: [String: Request] = [:]
    private var clock: UInt64 = 0
    /// Changes on reset, which makes older requests and responses void.
    private var session: UInt64 = 0

    init(service: any ActorRelationshipServicing) {
        self.service = service
    }

    /// Call this before fetching a relationship elsewhere, and pass the value to
    /// `seed` with the response.
    func beginFetch() -> UInt64 {
        clock += 1
        return clock
    }

    /// Returns the actor's entry, seeding it only when there is none yet. Safe to
    /// call from `body`. Views observe the entry.
    func entry(for snapshot: ActorRelationshipSnapshot) -> ActorRelationshipEntry {
        if let entry = entries[snapshot.actorID] {
            return entry
        }
        let entry = ActorRelationshipEntry(snapshot: snapshot, generation: 0)
        entries[snapshot.actorID] = entry
        return entry
    }

    /// Applies a response unless an action or a newer response came after it.
    func seed(_ snapshot: ActorRelationshipSnapshot, generation: UInt64) {
        guard generation > session else { return }
        if let entry = entries[snapshot.actorID] {
            entry.seed(snapshot, generation: generation)
        } else {
            entries[snapshot.actorID] = ActorRelationshipEntry(snapshot: snapshot, generation: generation)
        }
    }

    func snapshot(for actorID: String) -> ActorRelationshipSnapshot? {
        entries[actorID]?.snapshot
    }

    /// The request outlives a cancelled caller.
    func perform(
        _ action: RelationshipAction,
        actorID: String
    ) async -> Result<ActorRelationshipSnapshot, UserFacingError> {
        let previous = newestRequests[actorID]
        if let previous, previous.action == action {
            return await previous.task.value
        }

        let session = session
        clock += 1
        let id = clock
        let task = Task {
            _ = await previous?.task.value
            guard self.session == session else {
                return Result<ActorRelationshipSnapshot, UserFacingError>.failure(Self.signedOut)
            }
            let result = await send(action, actorID: actorID, session: session)
            if newestRequests[actorID]?.id == id {
                newestRequests[actorID] = nil
                entries[actorID]?.isPerformingAction = false
            }
            return result
        }
        newestRequests[actorID] = Request(id: id, action: action, task: task)
        entries[actorID]?.isPerformingAction = true
        return await task.value
    }

    /// Call on sign-out and on account change.
    func reset() {
        clock += 1
        session = clock
        for entry in entries.values {
            entry.isPerformingAction = false
        }
        entries = [:]
        newestRequests = [:]
    }

    private func send(
        _ action: RelationshipAction,
        actorID: String,
        session: UInt64
    ) async -> Result<ActorRelationshipSnapshot, UserFacingError> {
        do {
            let snapshot = try await service.perform(action, actorID: actorID)
            if self.session == session {
                clock += 1
                entry(for: snapshot).commit(snapshot, at: clock)
            }
            return .success(snapshot)
        } catch {
            return .failure(UserFacingErrorMapper.map(error, context: .relationship))
        }
    }

    private static let signedOut = UserFacingError(category: .signedOut, context: .relationship)
}
