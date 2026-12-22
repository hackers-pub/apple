import SwiftUI

enum PostEngagementSheet: Identifiable, Equatable {
    case reply, quote, shares, quotes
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
        case .shares:
            SharesListSheet(postID: postID)
        case .quotes:
            QuotesListSheet(postID: postID, onPostSelected: onPostSelected)
        case let .report(target):
            ReportContentSheet(target: target)
        }
    }
}
