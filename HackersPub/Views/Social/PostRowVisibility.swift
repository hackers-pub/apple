import Foundation
import Observation

/// What a list needs to know about a row that shows a post.
struct PostRowSubject {
    /// The post and, for a boost, the original.
    var postIDs: [String] = []
    /// The post that a share, bookmark, reaction or vote applies to.
    var interactionID: String?
    /// The author, the author of the original and whoever boosted it.
    var actorIDs: [String] = []
}

extension PostRowSubject {
    init(post: HackersPub.PostFields, sharerID: String? = nil) {
        self.init(
            postIDs: [post.id, post.sharedPost?.id].compactMap(\.self),
            interactionID: post.interactionID,
            actorIDs: [post.actor.id, post.sharedPost?.actor.id, sharerID].compactMap(\.self)
        )
    }
}

/// Hides rows whose post was deleted and rows that involve a blocked actor.
///
/// Reading it from a view's body observes the posts' shared state, so rows go
/// away wherever the action was taken.
@MainActor
@Observable
final class PostRowVisibility {
    /// Deletions announced for posts that have no entry in the store.
    private var deletedPostIDs: Set<String> = []
    @ObservationIgnored let interactions: PostInteractionStore
    @ObservationIgnored let relationships: ActorRelationshipCoordinator

    init(
        interactions: PostInteractionStore = .shared,
        relationships: ActorRelationshipCoordinator = .shared
    ) {
        self.interactions = interactions
        self.relationships = relationships
    }

    /// - Parameter profileActorID: The actor whose own profile shows the row. A
    ///   blocked actor's profile still lists their posts.
    func isHidden(_ subject: PostRowSubject, onProfileOf profileActorID: String? = nil) -> Bool {
        let isDeleted = subject.postIDs.contains { id in
            deletedPostIDs.contains(id) || interactions.entry(forID: id)?.isDeleted == true
        }
        if isDeleted {
            return true
        }
        let blocked = relationships.blockedActorIDs
        return !blocked.isEmpty && subject.actorIDs.contains { $0 != profileActorID && blocked.contains($0) }
    }

    func handlePostContentNotification(_ notification: Notification) {
        guard case let .postDeleted(postID)? = PostContentEventCenter.event(from: notification) else { return }
        deletedPostIDs.insert(postID)
    }

    /// Takes the server's word for the posts of a response. `generation` is the
    /// value of `interactions.beginFetch()` from before the request.
    func seed(_ posts: some Sequence<HackersPub.PostFields>, generation: UInt64) {
        for post in posts {
            interactions.seed(PostInteractionSeed(post: post), generation: generation)
        }
    }
}
