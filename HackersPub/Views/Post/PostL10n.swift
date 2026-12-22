import Foundation

enum PostL10n {
    static let reposted = localized("post.reposted")
    static let replyingTo = localized("post.replyingTo")
    static let repliesTitle = localized("post.replies.title")
    static let viewRepliesAction = localized("post.replies.viewAction")
    static let loadMoreReplies = localized("post.replies.loadMore")
    static let postTitle = localized("post.title")
    static let openAction = localized("notifications.post.open")
    static let shareAction = localized("post.share.action")
    static let unshareAction = localized("share.confirm.unshareAction")
    static let sharesTitle = localized("post.shares.title")
    static let viewSharesAction = localized("post.shares.showAction")
    static let quotesTitle = localized("post.quotes.title")
    static let quoteAction = localized("post.quotes.createAction")
    static let viewQuotesAction = localized("post.quotes.showAction")
    static let deleteAction = localized("post.action.delete")
    static let addBookmark = localized("bookmark.action.add")
    static let removeBookmark = localized("bookmark.action.remove")
    static let retry = localized("common.retry")
    static let cancel = localized("common.cancel")
    static let ok = localized("compose.error.ok")

    private static func localized(_ key: String) -> String {
        NSLocalizedString(key, comment: "Post interaction copy")
    }
}
