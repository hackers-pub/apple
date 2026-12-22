import Apollo
import Foundation

extension PostActionCoordinator {
    /// Shared by all windows, like the store it writes to.
    static let shared = PostActionCoordinator(store: .shared, service: LivePostActionService())
}

struct LivePostActionService: PostActionServicing {
    func setShared(_ isShared: Bool, postID: String) async throws -> PostInteractionServerState? {
        if isShared {
            let result = try await apolloClient.payload(of: HackersPub.SharePostMutation(postId: postID)).sharePost
            guard let post = result.asSharePostPayload?.originalPost else {
                throw ServiceResponseError(
                    invalidInputPath: result.asInvalidInputError?.inputPath,
                    isNotAuthenticated: result.asNotAuthenticatedError != nil,
                    isNotAllowed: result.asActorSuspendedError != nil || result.asOrganizationPermissionError != nil
                )
            }
            return PostInteractionServerState(
                viewerHasShared: post.viewerHasShared,
                shares: post.engagementStats.shares
            )
        }

        let result = try await apolloClient.payload(of: HackersPub.UnsharePostMutation(postId: postID)).unsharePost
        guard let post = result.asUnsharePostPayload?.originalPost else {
            throw ServiceResponseError(
                invalidInputPath: result.asInvalidInputError?.inputPath,
                isNotAuthenticated: result.asNotAuthenticatedError != nil
            )
        }
        return PostInteractionServerState(
            viewerHasShared: post.viewerHasShared,
            shares: post.engagementStats.shares
        )
    }

    func setBookmarked(_ isBookmarked: Bool, postID: String) async throws -> PostInteractionServerState? {
        if isBookmarked {
            let mutation = HackersPub.BookmarkPostMutation(postId: postID)
            let result = try await apolloClient.payload(of: mutation).bookmarkPost
            guard let post = result.asBookmarkPostPayload?.post else {
                throw ServiceResponseError(
                    invalidInputPath: result.asInvalidInputError?.inputPath,
                    isNotAuthenticated: result.asNotAuthenticatedError != nil
                )
            }
            return PostInteractionServerState(viewerHasBookmarked: post.viewerHasBookmarked)
        }

        let mutation = HackersPub.UnbookmarkPostMutation(postId: postID)
        let result = try await apolloClient.payload(of: mutation).unbookmarkPost
        guard let payload = result.asUnbookmarkPostPayload else {
            throw ServiceResponseError(
                invalidInputPath: result.asInvalidInputError?.inputPath,
                isNotAuthenticated: result.asNotAuthenticatedError != nil
            )
        }
        // The post is null once the viewer can no longer see it.
        return payload.post.map { PostInteractionServerState(viewerHasBookmarked: $0.viewerHasBookmarked) }
    }

    func setReaction(
        _ reaction: ReactionIdentity,
        active: Bool,
        postID: String
    ) async throws -> PostInteractionServerState? {
        let emoji: GraphQLNullable<String>
        let customEmojiID: GraphQLNullable<HackersPub.ID>
        switch reaction {
        case let .unicode(value):
            (emoji, customEmojiID) = (.some(value), .none)
        case let .custom(id, _, _):
            (emoji, customEmojiID) = (.none, .some(id))
        }

        if active {
            let mutation = HackersPub.AddReactionToPostMutation(
                postId: postID,
                emoji: emoji,
                customEmojiId: customEmojiID
            )
            let result = try await apolloClient.payload(of: mutation).addReactionToPost
            guard result.asAddReactionToPostPayload?.reaction != nil else {
                throw ServiceResponseError(
                    invalidInputPath: result.asInvalidInputError?.inputPath,
                    isNotAuthenticated: result.asNotAuthenticatedError != nil,
                    isNotAllowed: result.asActorSuspendedError != nil || result.asOrganizationPermissionError != nil
                )
            }
        } else {
            let mutation = HackersPub.RemoveReactionFromPostMutation(
                postId: postID,
                emoji: emoji,
                customEmojiId: customEmojiID
            )
            let result = try await apolloClient.payload(of: mutation).removeReactionFromPost
            guard result.asRemoveReactionFromPostPayload?.success == true else {
                throw ServiceResponseError(
                    invalidInputPath: result.asInvalidInputError?.inputPath,
                    isNotAuthenticated: result.asNotAuthenticatedError != nil
                )
            }
        }
        // Neither response reports the post's reactions.
        return nil
    }

    func delete(postID: String) async throws {
        let result = try await apolloClient.payload(of: HackersPub.DeletePostMutation(id: postID)).deletePost
        guard result.asDeletePostPayload != nil else {
            throw ServiceResponseError(
                invalidInputPath: result.asInvalidInputError?.inputPath,
                isNotAuthenticated: result.asNotAuthenticatedError != nil,
                isNotAllowed: result.asSharedPostDeletionNotAllowedError != nil
            )
        }
    }

    func vote(questionID: String, optionIndices: [Int]) async throws -> PollSnapshot {
        let mutation = HackersPub.VoteOnPollMutation(questionId: questionID, optionIndices: optionIndices.map(Int32.init))
        let result = try await apolloClient.payload(of: mutation).voteOnPoll
        guard let poll = result.asVoteOnPollPayload?.poll else {
            throw ServiceResponseError(
                invalidInputPath: result.asInvalidInputError?.inputPath,
                isNotAuthenticated: result.asNotAuthenticatedError != nil,
                isNotAllowed: result.asActorSuspendedError != nil || result.asOrganizationPermissionError != nil
            )
        }
        return PollSnapshot(poll.fragments.pollFields)
    }
}

extension PostInteractionSeed {
    /// For a boost, describes the original post, which is what actions apply to.
    init<Post: PostProtocol & ReactionCapablePostProtocol>(
        post: Post
    ) where Post.SharedPostType: ReactionCapablePostProtocol {
        if let original = post.sharedPost {
            self.init(original: original)
        } else {
            self.init(original: post)
        }
    }

    private init<Post: PostProtocol & ReactionCapablePostProtocol>(original post: Post) {
        self.init(
            postID: post.id,
            actorID: post.actor.id,
            viewerHasShared: post.viewerHasShared,
            viewerHasBookmarked: post.viewerHasBookmarked,
            shares: post.engagementStats.shares,
            quotes: post.engagementStats.quotes,
            replies: post.engagementStats.replies,
            reactions: post.engagementStats.reactions,
            reactionGroups: post.reactionGroupsSnapshot,
            poll: post.poll
        )
    }
}
