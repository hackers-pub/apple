import Apollo

/// One response of the detail query: the post and one page of its replies.
struct PostDetailPage: Sendable {
    typealias Article = HackersPub.PostDetailQuery.Data.Node.AsArticle

    let post: HackersPub.PostFields
    var parent: HackersPub.PostFields?
    var article: Article?
    var replies: [HackersPub.PostFields] = []
    /// `nil` when there are no more replies.
    var nextRepliesCursor: String?
}

protocol PostDetailLoading: Sendable {
    func page(postID: String, repliesAfter cursor: String?) async throws -> PostDetailPage
}

struct LivePostDetailLoader: PostDetailLoading {
    func page(postID: String, repliesAfter cursor: String?) async throws -> PostDetailPage {
        let response = try await apolloClient.fetch(
            query: HackersPub.PostDetailQuery(id: postID, repliesAfter: cursor.map { .some($0) } ?? .none),
            cachePolicy: .networkOnly
        )
        if let errors = response.errors, !errors.isEmpty {
            throw ServiceResponseError.graphQL(errors)
        }
        guard let node = response.data?.node, let post = node.asPost else {
            throw ServiceResponseError.notFound
        }
        let pageInfo = post.replies.pageInfo
        return PostDetailPage(
            post: post.fragments.postFields,
            parent: post.replyTarget?.fragments.postFields,
            article: node.asArticle,
            replies: post.replies.edges.map(\.node.fragments.postFields),
            nextRepliesCursor: pageInfo.hasNextPage ? pageInfo.endCursor : nil
        )
    }
}
