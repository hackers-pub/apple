import Foundation
@testable import HackersPub
import Observation
import Synchronization
import Testing

@MainActor
@Suite("Post interaction store")
struct PostInteractionStoreTests {
    private let store = PostInteractionStore()

    private func seed(
        _ id: String = "post",
        actor: String = "actor",
        shared: Bool = false,
        bookmarked: Bool = false,
        shares: Int = 5,
        groups: [ReactionGroupSnapshot]? = [],
        poll: PollSnapshot? = nil
    ) -> PostInteractionSeed {
        PostInteractionSeed(
            postID: id,
            actorID: actor,
            viewerHasShared: shared,
            viewerHasBookmarked: bookmarked,
            shares: shares,
            quotes: 1,
            replies: 2,
            reactions: groups?.reduce(0) { $0 + $1.totalCount } ?? 0,
            reactionGroups: groups,
            poll: poll
        )
    }

    private func group(_ emoji: String, _ count: Int, reacted: Bool = false) -> ReactionGroupSnapshot {
        ReactionGroupSnapshot(
            id: "emoji:\(emoji)",
            emoji: emoji,
            customEmojiName: nil,
            customEmojiImageUrl: nil,
            totalCount: count,
            viewerHasReacted: reacted
        )
    }

    @Test("Rows of one post share one entry, seeded once")
    func oneEntryPerPost() {
        let entry = store.entry(for: seed(shares: 5))
        #expect(store.entry(for: seed(shares: 9)) === entry)
        #expect(entry.shares == 5)
        #expect(store.entry(for: seed("other")) !== entry)
    }

    @Test("A response older than a local commit does not undo it")
    func staleSeedIgnored() throws {
        let entry = store.entry(for: seed())
        let generation = store.beginFetch()
        let ticket = try #require(store.begin(.share(true), on: "post"))
        store.commit(ticket, server: nil)
        var stale = seed(bookmarked: true)
        stale.replies = 7
        store.seed(stale, generation: generation)

        #expect(entry.viewerHasShared)
        #expect(entry.shares == 6)
        // The change did not touch these, so the response is news for them.
        #expect(entry.viewerHasBookmarked)
        #expect(entry.replies == 7)

        store.seed(seed(shares: 2), generation: store.beginFetch())
        #expect(!entry.viewerHasShared)
        #expect(entry.shares == 2)
    }

    @Test("Responses that arrive out of order keep the newest")
    func seedsOutOfOrder() {
        let entry = store.entry(for: seed())
        let older = store.beginFetch()
        let newer = store.beginFetch()
        store.seed(seed(shares: 20), generation: newer)
        store.seed(seed(shares: 10), generation: older)
        #expect(entry.shares == 20)
    }

    @Test("A response that already counts a pending change does not count it twice")
    func seedDuringPendingChange() throws {
        let entry = store.entry(for: seed())
        let ticket = try #require(store.begin(.share(true), on: "post"))
        store.seed(seed(shares: 5), generation: store.beginFetch())
        #expect(entry.shares == 6)
        store.seed(seed(shared: true, shares: 6), generation: store.beginFetch())
        #expect(entry.shares == 6)
        store.commit(ticket, server: nil)
        #expect(entry.shares == 6)
        #expect(entry.viewerHasShared)
    }

    @Test("A failed change takes back only itself")
    func rollbackIsIsolated() throws {
        let entry = store.entry(for: seed(groups: [group("🎉", 3)]))
        let share = try #require(store.begin(.share(true), on: "post"))
        let bookmark = try #require(store.begin(.bookmark(true), on: "post"))
        let party = try #require(store.begin(.reaction(.unicode("🎉"), active: true), on: "post"))
        let heart = try #require(store.begin(.reaction(.unicode("❤️"), active: true), on: "post"))
        #expect(entry.reactions == 5)

        store.rollback(party)
        store.commit(heart, server: nil)
        store.rollback(share)

        #expect(!entry.viewerHasShared)
        #expect(entry.shares == 5)
        #expect(entry.viewerHasBookmarked)
        #expect(entry.reactionGroups == [group("🎉", 3), group("❤️", 1, reacted: true)])
        #expect(entry.reactions == 4)
        store.commit(bookmark, server: nil)
        #expect(entry.viewerHasBookmarked)
    }

    @Test("An older change that is confirmed late does not replace a newer one")
    func lateCommitOfOlderChange() throws {
        let entry = store.entry(for: seed())
        let share = try #require(store.begin(.share(true), on: "post"))
        let unshare = try #require(store.begin(.share(false), on: "post"))
        #expect(!entry.viewerHasShared)
        store.commit(unshare, server: .init(viewerHasShared: false, shares: 5))
        #expect(!entry.viewerHasShared)
        store.commit(share, server: .init(viewerHasShared: true, shares: 6))
        #expect(!entry.viewerHasShared)
        #expect(entry.shares == 5)
    }

    @Test("Rolling back the newer of two changes shows the older one")
    func rollbackOfNewerChange() throws {
        let entry = store.entry(for: seed())
        let share = try #require(store.begin(.share(true), on: "post"))
        let unshare = try #require(store.begin(.share(false), on: "post"))
        store.commit(share, server: .init(viewerHasShared: true, shares: 8))
        #expect(entry.shares == 7)
        store.rollback(unshare)
        #expect(entry.viewerHasShared)
        #expect(entry.shares == 8)
    }

    @Test("A reaction list read before another reaction was confirmed does not erase it")
    func overlappingReactionResponses() throws {
        let entry = store.entry(for: seed())
        let party = try #require(store.begin(.reaction(.unicode("🎉"), active: true), on: "post"))
        let heart = try #require(store.begin(.reaction(.unicode("❤️"), active: true), on: "post"))
        store.commit(heart, server: .init(reactionGroups: [group("❤️", 1, reacted: true)], reactions: 1))
        store.commit(party, server: .init(reactionGroups: [group("🎉", 1, reacted: true)], reactions: 1))
        #expect(entry.reactions == 2)
        #expect(Set(entry.reactionGroups?.map(\.emoji) ?? []) == ["🎉", "❤️"])
    }

    @Test("Removing a reaction finds it with or without a variation selector")
    func reactionRemoval() throws {
        let entry = store.entry(for: seed(groups: [group("❤", 1, reacted: true), group("🎉", 2)]))
        let ticket = try #require(store.begin(.reaction(.unicode("❤️"), active: false), on: "post"))
        store.commit(ticket, server: nil)
        #expect(entry.reactionGroups == [group("🎉", 2)])
        #expect(entry.reactions == 2)

        let custom = ReactionIdentity.custom(id: "e1", shortcode: ":cat:", imageURL: nil)
        store.commit(try #require(store.begin(.reaction(custom, active: true), on: "post")), server: nil)
        #expect(entry.reactionGroups?.last?.id == "custom:e1")
        store.commit(try #require(store.begin(.reaction(custom, active: false), on: "post")), server: nil)
        #expect(entry.reactionGroups == [group("🎉", 2)])
    }

    @Test("A response without reactions or a poll keeps the known ones")
    func partialSeed() {
        let poll = PollSnapshot(
            id: "poll", ends: "", closed: false, multiple: false, viewerHasVoted: false, options: [], voters: 0
        )
        let entry = store.entry(for: seed(groups: [group("🎉", 2)], poll: poll))
        store.seed(seed(groups: nil), generation: store.beginFetch())
        #expect(entry.reactionGroups == [group("🎉", 2)])
        #expect(entry.poll == poll)
    }

    @Test("A deleted post stays deleted")
    func deletionSticks() throws {
        let entry = store.entry(for: seed())
        store.commit(try #require(store.begin(.delete, on: "post")), server: nil)
        store.seed(seed(), generation: store.beginFetch())
        #expect(entry.isDeleted)
    }

    @Test("Sign-out clears the viewer's state and voids what is in flight")
    func resetVoidsOldWork() throws {
        let entry = store.entry(for: seed(bookmarked: true))
        let generation = store.beginFetch()
        let ticket = try #require(store.begin(.share(true), on: "post"))
        store.reset()
        #expect(!entry.viewerHasShared)
        #expect(!entry.viewerHasBookmarked)
        #expect(entry.shares == 5)

        store.seed(seed(bookmarked: true), generation: generation)
        #expect(store.entry(forID: "post") == nil)
        let next = store.entry(for: seed())
        store.commit(ticket, server: nil)
        #expect(!next.viewerHasShared)
    }

    @Test("A change wakes only the post it belongs to")
    func observationIsPerPost() throws {
        let entry = store.entry(for: seed())
        let other = store.entry(for: seed("other"))
        let changes = ChangeCounter()
        withObservationTracking { _ = (entry.viewerHasShared, entry.shares) } onChange: { changes.record("post") }
        withObservationTracking { _ = (other.viewerHasShared, other.shares) } onChange: { changes.record("other") }
        withObservationTracking { _ = entry.poll } onChange: { changes.record("poll") }
        _ = try #require(store.begin(.share(true), on: "post"))
        #expect(changes.names == ["post"])
    }

    @Test("Blocking finds the posts an actor wrote")
    func postsByActor() {
        _ = store.entry(for: seed("a", actor: "blocked"))
        _ = store.entry(for: seed("b"))
        _ = store.entry(for: seed("c", actor: "blocked"))
        #expect(store.postIDs(byActorID: "blocked") == ["a", "c"])
    }
}

/// Observation callbacks are not bound to an actor.
private final class ChangeCounter: Sendable {
    private let storage = Mutex<[String]>([])

    var names: [String] {
        storage.withLock { $0 }
    }

    func record(_ name: String) {
        storage.withLock { $0.append(name) }
    }
}
