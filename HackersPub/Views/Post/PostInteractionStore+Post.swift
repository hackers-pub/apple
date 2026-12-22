extension PostInteractionStore {
    /// The entry that every row of this post reads. For a boost, the original's.
    func entry<Post: PostProtocol & ReactionCapablePostProtocol>(
        showing post: Post
    ) -> PostInteractionEntry where Post.SharedPostType: ReactionCapablePostProtocol {
        entry(forID: post.interactionID) ?? entry(for: PostInteractionSeed(post: post))
    }
}
