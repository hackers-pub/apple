import SwiftUI

enum PostEngagementSheet: Identifiable, Equatable {
    case reply, quote
    /// The lists say why the viewer got them instead of the action, if there is a reason.
    case shares(restriction: String?), quotes(restriction: String?)
    case report(ReportContentTarget)

    var id: String {
        switch self {
        case .reply: "reply"
        case .quote: "quote"
        case .shares: "shares"
        case .quotes: "quotes"
        case let .report(target): "report:" + target.id
        }
    }
}

struct PostEngagementSheetContent: View {
    let sheet: PostEngagementSheet
    let postID: String
    let onPostSelected: (String) -> Void

    var body: some View {
        switch sheet {
        case .reply:
            ComposeView(replyToPostId: postID)
        case .quote:
            ComposeView(quotedPostId: postID)
        case let .shares(restriction):
            SharesListSheet(postID: postID, restriction: restriction)
        case let .quotes(restriction):
            QuotesListSheet(postID: postID, restriction: restriction, onPostSelected: onPostSelected)
        case let .report(target):
            ReportContentSheet(target: target)
        }
    }
}
