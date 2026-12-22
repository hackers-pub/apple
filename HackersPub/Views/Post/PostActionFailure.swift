import Foundation

/// A post action that failed, for the bar's alert.
struct PostActionFailure: Equatable {
    enum Action {
        case share, bookmark, delete
    }

    let action: Action
    let error: UserFacingError

    var title: String {
        switch action {
        case .share:
            NSLocalizedString("post.repost.error.title", comment: "Repost error title")
        case .bookmark:
            NSLocalizedString("actorRelation.error.title", comment: "Generic action error title")
        case .delete:
            NSLocalizedString("delete.error.title", comment: "Delete error title")
        }
    }

    var canRetry: Bool {
        action != .delete && error.isRetryable
    }
}
