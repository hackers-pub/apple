/// What the interface calls a post.
enum PostKind: CaseIterable {
    case note, article, post

    /// A boost is called what its original is.
    init(_ post: some PostProtocol) {
        if post.sharedPost?.isArticle ?? post.isArticle {
            self = .article
        } else if post.sharedPost?.poll ?? post.poll != nil {
            self = .post
        } else {
            self = .note
        }
    }
}
