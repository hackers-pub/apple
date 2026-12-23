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

/// Posts that a reply belongs to, from its parent up to the start of the thread.
struct PostAncestorPage: Sendable {
    let posts: [HackersPub.PostFields]
    let nextCursor: String?
}

protocol PostDetailLoading: Sendable {
    func page(postID: String, repliesAfter cursor: String?) async throws -> PostDetailPage
    func ancestors(ofPost postID: String, after cursor: String?) async throws -> PostAncestorPage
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

    func ancestors(ofPost postID: String, after cursor: String?) async throws -> PostAncestorPage {
        let query = HackersPub.PostAncestorQuery(id: postID, first: 10, after: cursor.map { .some($0) } ?? .none)
        guard let ancestors = try await apolloClient.data(of: query, cachePolicy: .networkOnly).node?.asPost?.ancestors else {
            throw ServiceResponseError.notFound
        }
        let pageInfo = ancestors.pageInfo
        return PostAncestorPage(
            posts: ancestors.edges.map(\.node.fragments.postFields),
            nextCursor: pageInfo.hasNextPage ? pageInfo.endCursor : nil
        )
    }
}
