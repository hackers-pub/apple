import Foundation
import Observation
import SwiftUI

enum ReactionIdentity: Hashable, Sendable {
    case unicode(String)
    /// `id` is the custom emoji's global ID, which the server needs to remove it.
    case custom(id: String, shortcode: String, imageURL: URL?)
}

/// What a server response says about one post. For a boost, describe the
/// original post.
struct PostInteractionSeed: Equatable, Sendable {
    let postID: String
    let actorID: String
    var viewerHasShared: Bool
    var viewerHasBookmarked: Bool
    var shares: Int
    var quotes: Int
    var replies: Int
    var reactions: Int
    /// `nil` when the response did not include them.
    var reactionGroups: [ReactionGroupSnapshot]?
    /// `nil` when the post has no poll or the response did not include it.
    var poll: PollSnapshot?
}

enum PostInteractionChange: Equatable, Sendable {
    case share(Bool)
    case bookmark(Bool)
    case reaction(ReactionIdentity, active: Bool)
    case vote(optionIndices: [Int])
    case delete
}

/// The fields a mutation response reported. Only fields that belong to the
/// ticket's change are used; `nil` means the response did not report the field.
struct PostInteractionServerState: Equatable, Sendable {
    var viewerHasShared: Bool?
    var shares: Int?
    var viewerHasBookmarked: Bool?
    var reactionGroups: [ReactionGroupSnapshot]?
    var reactions: Int?
    var poll: PollSnapshot?
}

/// One change in flight. Commit or roll back every ticket.
struct PostInteractionTicket: Equatable, Sendable {
    let postID: String
    let change: PostInteractionChange
    fileprivate let startedAt: UInt64
    fileprivate let session: UInt64
}

/// The current interaction state of one post, shared by every row that shows it.
///
/// The visible values are the confirmed values with every pending change applied
/// in order, so dropping one change leaves the others in place.
@MainActor
@Observable
final class PostInteractionEntry {
    let postID: String
    let actorID: String
    private(set) var viewerHasShared: Bool
    private(set) var viewerHasBookmarked: Bool
    private(set) var isDeleted = false
    private(set) var shares: Int
    private(set) var quotes: Int
    private(set) var replies: Int
    private(set) var reactions: Int
    private(set) var reactionGroups: [ReactionGroupSnapshot]?
    private(set) var poll: PollSnapshot?

    @ObservationIgnored private var confirmed: PostInteractionValues
    @ObservationIgnored private var pending: [PostInteractionTicket] = []
    @ObservationIgnored private var seededAt: UInt64
    @ObservationIgnored private var committedAt: [PostInteractionField: UInt64] = [:]
    @ObservationIgnored private var newestCommittedTicket: [PostInteractionKey: UInt64] = [:]

    fileprivate init(seed: PostInteractionSeed, generation: UInt64) {
        postID = seed.postID
        actorID = seed.actorID
        viewerHasShared = seed.viewerHasShared
        viewerHasBookmarked = seed.viewerHasBookmarked
        shares = seed.shares
        quotes = seed.quotes
        replies = seed.replies
        reactions = seed.reactions
        reactionGroups = seed.reactionGroups
        poll = seed.poll
        confirmed = PostInteractionValues(seed: seed)
        seededAt = generation
    }

    fileprivate func seed(_ seed: PostInteractionSeed, generation: UInt64) {
        guard generation >= seededAt else { return }
        seededAt = generation

        func isCurrent(_ field: PostInteractionField) -> Bool {
            generation > committedAt[field, default: 0]
        }

        confirmed.quotes = seed.quotes
        confirmed.replies = seed.replies
        if isCurrent(.share) {
            confirmed.viewerHasShared = seed.viewerHasShared
            confirmed.shares = seed.shares
        }
        if isCurrent(.bookmark) {
            confirmed.viewerHasBookmarked = seed.viewerHasBookmarked
        }
        if isCurrent(.reactions) {
            confirmed.reactions = seed.reactions
            confirmed.reactionGroups = seed.reactionGroups ?? confirmed.reactionGroups
        }
        if isCurrent(.poll) {
            confirmed.poll = seed.poll ?? confirmed.poll
        }
        publish()
    }

    fileprivate func begin(_ ticket: PostInteractionTicket) {
        pending.append(ticket)
        publish()
    }

    fileprivate func commit(
        _ ticket: PostInteractionTicket,
        server: PostInteractionServerState?,
        sentAt: UInt64,
        at time: UInt64
    ) {
        guard let index = pending.firstIndex(of: ticket) else { return }
        pending.remove(at: index)
        defer { publish() }

        // A newer change of the same kind is already confirmed.
        guard !isSuperseded(ticket) else { return }
        let field = ticket.change.field
        // Another reaction may have been confirmed after this request was sent,
        // so this response's list of reactions may lack it.
        let isServerStateCurrent = committedAt[field, default: 0] < sentAt
        confirmed.apply(ticket.change)
        if let server, isServerStateCurrent {
            confirmed.adopt(server, for: field)
        }
        committedAt[field] = time
        newestCommittedTicket[ticket.change.key] = ticket.startedAt
    }

    fileprivate func rollback(_ ticket: PostInteractionTicket) {
        guard let index = pending.firstIndex(of: ticket) else { return }
        pending.remove(at: index)
        publish()
    }

    /// Clears what belonged to the signed-out account from rows still on screen.
    fileprivate func forgetViewer() {
        pending = []
        confirmed.forgetViewer()
        publish()
    }

    private func isSuperseded(_ ticket: PostInteractionTicket) -> Bool {
        newestCommittedTicket[ticket.change.key, default: 0] > ticket.startedAt
    }

    private func publish() {
        var values = confirmed
        for ticket in pending where !isSuperseded(ticket) {
            values.apply(ticket.change)
        }
        update(\.viewerHasShared, to: values.viewerHasShared)
        update(\.viewerHasBookmarked, to: values.viewerHasBookmarked)
        update(\.isDeleted, to: values.isDeleted)
        update(\.shares, to: values.shares)
        update(\.quotes, to: values.quotes)
        update(\.replies, to: values.replies)
        update(\.reactions, to: values.reactions)
        update(\.reactionGroups, to: values.reactionGroups)
        update(\.poll, to: values.poll)
    }

    /// Skips equal values so that observers are not woken for nothing.
    private func update<Value: Equatable>(
        _ keyPath: ReferenceWritableKeyPath<PostInteractionEntry, Value>,
        to value: Value
    ) {
        if self[keyPath: keyPath] != value {
            self[keyPath: keyPath] = value
        }
    }
}

/// Holds one entry per post. The dictionary is not observed: a row observes only
/// its own entry. A view without an entry can observe the deleted posts.
@MainActor
@Observable
final class PostInteractionStore {
    /// Shared by all windows.
    nonisolated static let shared = PostInteractionStore()

    /// Posts deleted here since the last reset.
    private(set) var deletedPostIDs: Set<String> = []

    @ObservationIgnored private var entries: [String: PostInteractionEntry] = [:]
    @ObservationIgnored private var clock: UInt64 = 0
    /// Changes on reset, which makes older tickets and responses void.
    @ObservationIgnored private(set) var session: UInt64 = 0

    nonisolated init() {}

    /// Call this before sending a request, and pass the value to `seed` with its
    /// response. It orders the response against changes made in the meantime.
    func beginFetch() -> UInt64 {
        clock += 1
        return clock
    }

    /// Returns the post's entry, seeding it only when there is none yet. Safe to
    /// call from `body`.
    func entry(for seed: PostInteractionSeed) -> PostInteractionEntry {
        if let entry = entries[seed.postID] {
            return entry
        }
        // Generation 0: any fetched response is newer than this row's copy.
        let entry = PostInteractionEntry(seed: seed, generation: 0)
        entries[seed.postID] = entry
        return entry
    }

    func entry(forID id: String) -> PostInteractionEntry? {
        entries[id]
    }

    /// Applies a response. Values changed here after `generation`, and responses
    /// to older requests, never overwrite newer state.
    func seed(_ seed: PostInteractionSeed, generation: UInt64) {
        guard generation > session else { return }
        if let entry = entries[seed.postID] {
            entry.seed(seed, generation: generation)
        } else {
            entries[seed.postID] = PostInteractionEntry(seed: seed, generation: generation)
        }
    }

    /// Shows a change at once. Returns `nil` when the post has no entry.
    func begin(_ change: PostInteractionChange, on id: String) -> PostInteractionTicket? {
        guard let entry = entries[id] else { return nil }
        clock += 1
        let ticket = PostInteractionTicket(postID: id, change: change, startedAt: clock, session: session)
        entry.begin(ticket)
        return ticket
    }

    /// Pass the value of `beginFetch` as `sentAt` when the request was sent some
    /// time after the ticket was made.
    func commit(_ ticket: PostInteractionTicket, server: PostInteractionServerState?, sentAt: UInt64? = nil) {
        guard isValid(ticket) else { return }
        clock += 1
        entries[ticket.postID]?.commit(
            ticket,
            server: server,
            sentAt: sentAt ?? ticket.startedAt,
            at: clock
        )
        if ticket.change == .delete {
            deletedPostIDs.insert(ticket.postID)
        }
    }

    func rollback(_ ticket: PostInteractionTicket) {
        guard isValid(ticket) else { return }
        entries[ticket.postID]?.rollback(ticket)
    }

    /// Whether the ticket was made since the last reset.
    func isValid(_ ticket: PostInteractionTicket) -> Bool {
        ticket.session == session
    }

    /// The posts written by an actor, for feeds to drop after a block. Feeds must
    /// also drop rows that the actor boosted, which only they know.
    func postIDs(byActorID id: String) -> Set<String> {
        Set(entries.values.lazy.filter { $0.actorID == id }.map(\.postID))
    }

    /// Call on sign-out and on account change.
    func reset() {
        clock += 1
        session = clock
        for entry in entries.values {
            entry.forgetViewer()
        }
        entries = [:]
        deletedPostIDs = []
    }
}

extension EnvironmentValues {
    @Entry var postInteractionStore: PostInteractionStore = .shared
}
