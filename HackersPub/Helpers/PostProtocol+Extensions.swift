import ApolloAPI
import Foundation

// MARK: - Mention Utilities

func normalizedMentionHandle(_ handle: String) -> String {
    let trimmed = handle.trimmingCharacters(in: .whitespacesAndNewlines)
    let withoutPrefix = trimmed.hasPrefix("@") ? String(trimmed.dropFirst()) : trimmed
    return withoutPrefix.lowercased()
}

func orderedMentionHandles(
    authorHandle: String,
    mentionedHandles: [String],
    excludingHandle: String? = nil
) -> [String] {
    let excludedHandle = excludingHandle.map(normalizedMentionHandle)
    var seen = Set<String>()

    return ([authorHandle] + mentionedHandles).compactMap { handle in
        let normalized = normalizedMentionHandle(handle)
        guard !normalized.isEmpty,
              normalized != excludedHandle,
              seen.insert(normalized).inserted
        else {
            return nil
        }
        return handle
    }
}

/// Extract the post author followed by its selected mention handles.
/// - Parameters:
///   - post: The post to extract mentions from
///   - excludingHandle: The handle to exclude from the mention list (usually the current user's handle)
/// - Returns: Ordered, deduplicated mention handles with the post author first.
func getMentionHandles<P: PostProtocol>(
    from post: P,
    excludingHandle: String? = nil
) -> [String] {
    orderedMentionHandles(
        authorHandle: post.actor.handle,
        mentionedHandles: post.mentionedHandles,
        excludingHandle: excludingHandle
    )
}

extension HackersPub.ActorByHandleQuery.Data.ActorByHandle: Identifiable {}

// MARK: - Fragment conformances

// Queries reach these through .fragments.postFields; query types conform to nothing.

extension HackersPub.ActorFields: ActorProtocol {}
extension HackersPub.QuotedPostFields.Actor: ActorProtocol {}
extension HackersPub.PostCoreFields.EngagementStats: EngagementStatsProtocol {}

extension HackersPub.QuotedPostFields.Medium: MediaProtocol {
    var mimeType: String { type }
}

extension HackersPub.PostFields.QuotedPost: QuotedPostProtocol {
    var visibility: PostVisibilityKind { PostVisibilityKind(rawVisibility) }
}

extension HackersPub.PostFields.SharedPost.QuotedPost: QuotedPostProtocol {
    var visibility: PostVisibilityKind { PostVisibilityKind(rawVisibility) }
}

/// What a post and the original of a boost have in common.
protocol PostCoreSelection: ReactionCapablePostProtocol {
    var core: HackersPub.PostCoreFields { get }
}

extension PostCoreSelection {
    var visibility: PostVisibilityKind { PostVisibilityKind(core.rawVisibility) }
    var isArticle: Bool { core.__typename == "Article" }
    var mentionedHandles: [String] { core.mentions.edges.map(\.node.handle) }
    var poll: PollSnapshot? { core.asQuestion?.poll.map { PollSnapshot($0.fragments.pollFields) } }
    var reactionGroupsSnapshot: [ReactionGroupSnapshot] { core.reactionGroups.compactMap(ReactionGroupSnapshot.init) }
}

extension HackersPub.PostFields: PostProtocol, PostCoreSelection {
    var core: HackersPub.PostCoreFields { fragments.postCoreFields }
}

extension HackersPub.PostFields.SharedPost: PostProtocol, PostCoreSelection {
    var core: HackersPub.PostCoreFields { fragments.postCoreFields }
    /// A boost always points at an original, never at another boost.
    var sharedPost: HackersPub.PostFields.SharedPost? { nil }
}

// MARK: - Value conversions

extension PostVisibilityKind {
    init(_ value: GraphQLEnum<HackersPub.PostVisibility>) {
        switch value {
        case .case(.public): self = .public
        case .case(.unlisted): self = .unlisted
        case .case(.followers): self = .followers
        case .case(.direct): self = .direct
        case .case(.none): self = .none
        case let .unknown(rawValue): self = .unknown(rawValue)
        }
    }
}

extension PollSnapshot {
    init(_ poll: HackersPub.PollFields) {
        self.init(
            id: poll.id,
            ends: poll.ends,
            closed: poll.closed,
            multiple: poll.multiple,
            viewerHasVoted: poll.viewerHasVoted,
            options: poll.options.map {
                Option(index: $0.index, title: $0.title, votes: $0.votes.totalCount, viewerHasVoted: $0.viewerHasVoted)
            },
            voters: poll.voters.totalCount
        )
    }
}

private extension ReactionGroupSnapshot {
    init?(_ group: HackersPub.PostCoreFields.ReactionGroup) {
        if let group = group.asEmojiReactionGroup {
            self.init(
                id: "emoji:\(group.emoji)",
                emoji: group.emoji,
                customEmojiName: nil,
                customEmojiImageUrl: nil,
                totalCount: group.reactors.totalCount,
                viewerHasReacted: group.reactors.viewerHasReacted
            )
        } else if let group = group.asCustomEmojiReactionGroup {
            self.init(
                id: "custom:\(group.customEmoji.id)",
                emoji: nil,
                customEmojiName: group.customEmoji.name,
                customEmojiImageUrl: group.customEmoji.imageUrl,
                totalCount: group.reactors.totalCount,
                viewerHasReacted: group.reactors.viewerHasReacted
            )
        } else {
            return nil
        }
    }
}
