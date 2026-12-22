import Apollo
import ApolloAPI
import Foundation

struct ReactorInfo: Identifiable, Equatable, Sendable {
    let id: String
    let name: String?
    let handle: String
    let avatarUrl: String
}

/// One page of the people who used a reaction.
struct ReactorsPage: Equatable, Sendable {
    let reactors: [ReactorInfo]
    /// `nil` when there are no more.
    let nextCursor: String?
}

struct ReactionGroupInfo: Identifiable, Equatable {
    let reaction: ReactionIdentity
    var reactors: [ReactorInfo]
    let totalCount: Int
    /// `nil` when every reactor is loaded.
    var nextCursor: String?

    /// Groups of one emoji in two spellings stay apart, as on the server.
    var id: String {
        switch reaction {
        case let .unicode(emoji): "emoji:" + emoji
        case .custom: reaction.key
        }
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

    @MainActor
    static func fetchReactors(
        postID: String,
        reaction: ReactionIdentity,
        after cursor: String
    ) async throws -> ReactorsPage {
        let emoji: GraphQLNullable<String>
        let customEmojiID: GraphQLNullable<HackersPub.ID>
        switch reaction {
        case let .unicode(value):
            (emoji, customEmojiID) = (.some(value), .none)
        case let .custom(id, _, _):
            (emoji, customEmojiID) = (.none, .some(id))
        }
        let query = HackersPub.ReactionReactorsQuery(
            id: postID,
            emoji: emoji,
            customEmojiId: customEmojiID,
            first: 30,
            after: .some(cursor)
        )
        let data = try await apolloClient.data(of: query, cachePolicy: .networkOnly)
        // Without a group, the last person took the reaction back.
        guard let reactors = data.node?.asPost?.reactionGroup?.reactors else {
            return ReactorsPage(reactors: [], nextCursor: nil)
        }
        return ReactorsPage(
            reactors: reactors.edges.map { ReactorInfo($0.node.fragments.actorFields) },
            nextCursor: reactors.pageInfo.hasNextPage ? reactors.pageInfo.endCursor : nil
        )
    }
}

private extension ReactionGroupInfo {
    init?(_ group: HackersPub.PostDetailQuery.Data.Node.AsPost.ReactionDetail) {
        if let group = group.asEmojiReactionGroup {
            self.init(
                reaction: .unicode(group.emoji),
                reactors: group.reactors.edges.map { ReactorInfo($0.node.fragments.actorFields) },
                totalCount: group.reactors.totalCount,
                nextCursor: group.reactors.pageInfo.hasNextPage ? group.reactors.pageInfo.endCursor : nil
            )
        } else if let group = group.asCustomEmojiReactionGroup {
            self.init(
                reaction: .custom(
                    id: group.customEmoji.id,
                    shortcode: group.customEmoji.name,
                    imageURL: URL(string: group.customEmoji.imageUrl)
                ),
                reactors: group.reactors.edges.map { ReactorInfo($0.node.fragments.actorFields) },
                totalCount: group.reactors.totalCount,
                nextCursor: group.reactors.pageInfo.hasNextPage ? group.reactors.pageInfo.endCursor : nil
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
