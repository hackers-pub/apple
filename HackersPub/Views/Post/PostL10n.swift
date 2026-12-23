import Foundation

enum PostL10n {
    static let reposted = localized("post.reposted")
    static let replyingTo = localized("post.replyingTo")
    static let repliesTitle = localized("post.replies.title")
    static let viewRepliesAction = localized("post.replies.viewAction")
    static let loadMoreReplies = localized("post.replies.loadMore")
    static let continueThread = localized("post.thread.continue")
    static let loadingEarlierPosts = localized("post.thread.loadingEarlier")
    static let postTitle = localized("post.title")
    static let openAction = localized("notifications.post.open")
    static let replyAction = localized("post.reply.action")
    static let replyUnavailable = localized("post.reply.unavailable")
    static let repostUnavailable = localized("post.repost.unavailable")
    static let quoteUnavailable = localized("post.quote.unavailable")
    static let postUnavailable = localized("post.unavailable")
    static let shareLinkAction = localized("post.share.action")
    static let repostAction = localized("post.repost.action")
    static let undoRepostAction = localized("post.repost.undoAction")
    static let viewSharesAction = localized("post.shares.showAction")
    static let quoteAction = localized("post.quotes.createAction")
    static let viewQuotesAction = localized("post.quotes.showAction")
    static let addBookmark = localized("bookmark.action.add")
    static let removeBookmark = localized("bookmark.action.remove")
    static let retry = localized("common.retry")
    static let cancel = localized("common.cancel")
    static let ok = localized("compose.error.ok")

    private static func localized(_ key: String) -> String {
        NSLocalizedString(key, comment: "Post interaction copy")
    }
}

extension PostKind {
    var deleteAction: String {
        switch self {
        case .note: NSLocalizedString("post.action.delete", comment: "Delete a note")
        case .article: NSLocalizedString("post.action.delete.article", comment: "Delete an article")
        case .post: NSLocalizedString("post.action.delete.post", comment: "Delete a post of any other type")
        }
    }

    var deleteQuestion: String {
        switch self {
        case .note: NSLocalizedString("delete.confirm.title", comment: "Confirms deleting a note")
        case .article: NSLocalizedString("delete.confirm.title.article", comment: "Confirms deleting an article")
        case .post: NSLocalizedString("delete.confirm.title.post", comment: "Confirms deleting any other post")
        }
    }

    var repostQuestion: String {
        switch self {
        case .note: NSLocalizedString("post.repost.confirm.note", comment: "Confirms reposting a note")
        case .article: NSLocalizedString("post.repost.confirm.article", comment: "Confirms reposting an article")
        case .post: NSLocalizedString("post.repost.confirm.post", comment: "Confirms reposting any other post")
        }
    }

    var undoRepostQuestion: String {
        switch self {
        case .note: NSLocalizedString("post.repost.undoConfirm.note", comment: "Confirms undoing a note's repost")
        case .article: NSLocalizedString("post.repost.undoConfirm.article", comment: "Confirms undoing an article's repost")
        case .post: NSLocalizedString("post.repost.undoConfirm.post", comment: "Confirms undoing any other repost")
        }
    }
}
