enum BookmarkFeedPostContentAction: Equatable {
    case none
    case authoritativeRefresh
    case remove(nodeIDs: [String])
}

enum BookmarkFeedIntegration {
    static func action(
        postID: String,
        isBookmarked: Bool,
        edges: [BookmarkEdge]
    ) -> BookmarkFeedPostContentAction {
        action(
            for: .bookmarkChanged(postID: postID, isBookmarked: isBookmarked),
            edges: edges,
            eventGeneration: 0,
            activeGeneration: 0
        )
    }

    static func action(
        for event: PostContentEvent,
        edges: [BookmarkEdge],
        eventGeneration: Int,
        activeGeneration: Int
    ) -> BookmarkFeedPostContentAction {
        switch event {
        case .bookmarkChanged(_, true):
            return .authoritativeRefresh
        case .replyCreated:
            return .none
        case .postDeleted, .bookmarkChanged(_, false):
            break
        }

        let action = PostContentListEventRouter.route(
            event,
            host: .bookmarks,
            rows: edges.map {
                postListItemIdentity(rowID: $0.node.id, post: $0.node.fragments.postFields)
            },
            eventGeneration: eventGeneration,
            activeGeneration: activeGeneration
        )
        guard case let .remove(nodeIDs) = action else { return .none }
        return .remove(nodeIDs: nodeIDs)
    }
}
