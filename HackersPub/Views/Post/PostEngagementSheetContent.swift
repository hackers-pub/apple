import SwiftUI

enum PostEngagementSheet: Identifiable {
    case reply, quote, shares, quotes

    var id: Self {
        self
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
        }
    }
}
