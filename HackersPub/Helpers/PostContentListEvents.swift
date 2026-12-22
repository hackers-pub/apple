import Foundation

enum PostContentListHost: CaseIterable {
    case timeline
    case explore
    case search
    case actorProfile
    case bookmarks
    case newsSharingPosts
    case sharesSheet
}

struct PostListItemIdentity: Equatable {
    let rowID: String
    let postID: String
    let displayedPostID: String?

    func matchesDeletedPost(_ postID: String) -> Bool {
        self.postID == postID || displayedPostID == postID
    }
}

func postListItemIdentity<Post: PostProtocol>(rowID: String, post: Post) -> PostListItemIdentity {
    PostListItemIdentity(
        rowID: rowID,
        postID: post.id,
        displayedPostID: post.sharedPost?.id
    )
}

enum PostContentListEventAction: Equatable {
    case none
    case remove(rowIDs: [String])
}

enum PostContentListEventRouter {
    static func route(
        _ event: PostContentEvent,
        host: PostContentListHost,
        rows: [PostListItemIdentity],
        eventGeneration: Int,
        activeGeneration: Int
    ) -> PostContentListEventAction {
        _ = host
        guard eventGeneration == activeGeneration else { return .none }
        let postID: String
        switch event {
        case let .postDeleted(deletedPostID):
            postID = deletedPostID
        case let .bookmarkChanged(changedPostID, isBookmarked):
            guard host == .bookmarks, !isBookmarked else { return .none }
            postID = changedPostID
        case .replyCreated:
            return .none
        }

        let rowIDs = rows
            .filter { $0.matchesDeletedPost(postID) }
            .map(\.rowID)
        return rowIDs.isEmpty ? .none : .remove(rowIDs: rowIDs)
    }
}

enum PostBookmarkContentEventRouter {
    static func bookmarkedState(
        from event: PostContentEvent,
        targetPostID: String
    ) -> Bool? {
        guard case let .bookmarkChanged(postID, isBookmarked) = event,
              postID == targetPostID
        else {
            return nil
        }
        return isBookmarked
    }
}

enum PostContentEvent: Equatable {
    case replyCreated(parentPostID: String, replyPostID: String)
    case postDeleted(postID: String)
    case bookmarkChanged(postID: String, isBookmarked: Bool)

    static func replyCreated(
        createdPostID: String,
        replyTargetID: String?
    ) -> PostContentEvent? {
        guard let replyTargetID else { return nil }
        return .replyCreated(parentPostID: replyTargetID, replyPostID: createdPostID)
    }
}

extension Notification.Name {
    static let postContentDidChange = Notification.Name("PostContentDidChange")
}

enum PostContentEventCenter {
    @MainActor
    static func publish(
        _ event: PostContentEvent,
        center: NotificationCenter = .default
    ) {
        center.post(name: .postContentDidChange, object: event)
    }

    static func event(from notification: Notification) -> PostContentEvent? {
        notification.object as? PostContentEvent
    }
}

@MainActor
enum PostBookmarkChangePropagation {
    static func resolve(
        postID: String,
        authoritativeState: Bool?,
        fallbackState: Bool,
        onChange: ((String, Bool) -> Void)?,
        center: NotificationCenter = .default
    ) -> Bool {
        guard let authoritativeState else { return fallbackState }
        onChange?(postID, authoritativeState)
        PostContentEventCenter.publish(
            .bookmarkChanged(postID: postID, isBookmarked: authoritativeState),
            center: center
        )
        return authoritativeState
    }
}
