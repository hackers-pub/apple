/// Discards a bar's sheets and confirmations when it is reused for another post.
/// A type of its own, so that it never equals the row ID that a feed scrolls to.
struct PostEngagementBarIdentity: Hashable {
    let postID: String
}
