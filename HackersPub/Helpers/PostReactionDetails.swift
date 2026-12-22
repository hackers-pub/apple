import Apollo

struct ReactorInfo: Identifiable, Equatable {
    let id: String
    let name: String?
    let handle: String
    let avatarUrl: String
}

struct ReactionGroupInfo: Identifiable, Equatable {
    let emoji: String
    let customEmojiUrl: String?
    let reactors: [ReactorInfo]
    let totalCount: Int

    var id: String {
        if let customEmojiUrl {
            return "custom:\(emoji):\(customEmojiUrl)"
        }
        return "emoji:\(emoji)"
    }
}

/// Who reacted to a post, and the state its response reported.
struct PostReactionDetails {
    let reactions: [ReactionGroupInfo]
    let seed: PostInteractionSeed

    @MainActor
    static func fetch(postID: String) async throws -> PostReactionDetails {
        let response = try await apolloClient.fetch(
            query: HackersPub.PostDetailQuery(id: postID, repliesAfter: nil),
            cachePolicy: .networkOnly
        )
        if let errors = response.errors, !errors.isEmpty {
            throw ServiceResponseError.graphQL(errors)
        }
        guard let post = response.data?.node?.asPost else {
            throw ServiceResponseError.notFound
        }
        return PostReactionDetails(
            reactions: post.reactionDetails.compactMap(ReactionGroupInfo.init),
            seed: PostInteractionSeed(post: post.fragments.postFields)
        )
    }
}

private extension ReactionGroupInfo {
    init?(_ group: HackersPub.PostDetailQuery.Data.Node.AsPost.ReactionDetail) {
        if let group = group.asEmojiReactionGroup {
            self.init(
                emoji: group.emoji,
                customEmojiUrl: nil,
                reactors: group.reactors.edges.map { ReactorInfo($0.node.fragments.actorFields) },
                totalCount: group.reactors.totalCount
            )
        } else if let group = group.asCustomEmojiReactionGroup {
            self.init(
                emoji: group.customEmoji.name,
                customEmojiUrl: group.customEmoji.imageUrl,
                reactors: group.reactors.edges.map { ReactorInfo($0.node.fragments.actorFields) },
                totalCount: group.reactors.totalCount
            )
        } else {
            return nil
        }
    }
}

private extension ReactorInfo {
    init(_ actor: HackersPub.ActorFields) {
        self.init(id: actor.id, name: actor.name, handle: actor.handle, avatarUrl: actor.avatarUrl)
    }
}
