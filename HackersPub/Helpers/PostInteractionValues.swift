import Foundation

/// Fields that one kind of change writes, and that one response reports together.
enum PostInteractionField: Hashable {
    case share, bookmark, reactions, poll, deletion
}

/// Changes with the same key replace each other. Reactions with different emoji
/// do not.
enum PostInteractionKey: Hashable {
    case share, bookmark, poll, deletion
    case reaction(String)
}

extension PostInteractionChange {
    var field: PostInteractionField {
        switch self {
        case .share: .share
        case .bookmark: .bookmark
        case .reaction: .reactions
        case .vote: .poll
        case .delete: .deletion
        }
    }

    var key: PostInteractionKey {
        switch self {
        case .share: .share
        case .bookmark: .bookmark
        case let .reaction(identity, _): .reaction(identity.key)
        case .vote: .poll
        case .delete: .deletion
        }
    }
}

extension ReactionIdentity {
    /// Equal for the same reaction, whatever its variation selector or metadata.
    var key: String {
        switch self {
        case let .unicode(emoji):
            "emoji:" + emoji
                .replacingOccurrences(of: "\u{FE0E}", with: "")
                .replacingOccurrences(of: "\u{FE0F}", with: "")
        case let .custom(id, _, _):
            "custom:" + id
        }
    }
}

/// The pure rules for how changes and responses combine.
struct PostInteractionValues {
    var viewerHasShared: Bool
    var viewerHasBookmarked: Bool
    var isDeleted = false
    var shares: Int
    var quotes: Int
    var replies: Int
    var reactions: Int
    var reactionGroups: [ReactionGroupSnapshot]?
    var poll: PollSnapshot?

    init(seed: PostInteractionSeed) {
        viewerHasShared = seed.viewerHasShared
        viewerHasBookmarked = seed.viewerHasBookmarked
        shares = seed.shares
        quotes = seed.quotes
        replies = seed.replies
        reactions = seed.reactions
        reactionGroups = seed.reactionGroups
        poll = seed.poll
    }

    /// Applying a change to values that already include it does nothing, so a
    /// response that already counts the change is not counted twice.
    mutating func apply(_ change: PostInteractionChange) {
        switch change {
        case let .share(isShared):
            guard viewerHasShared != isShared else { return }
            viewerHasShared = isShared
            shares = max(0, shares + (isShared ? 1 : -1))
        case let .bookmark(isBookmarked):
            viewerHasBookmarked = isBookmarked
        case let .reaction(identity, active):
            applyReaction(identity, active: active)
        case let .vote(optionIndices):
            poll = poll?.voting(for: optionIndices)
        case .delete:
            isDeleted = true
        }
    }

    mutating func adopt(_ server: PostInteractionServerState, for field: PostInteractionField) {
        switch field {
        case .share:
            viewerHasShared = server.viewerHasShared ?? viewerHasShared
            shares = server.shares ?? shares
        case .bookmark:
            viewerHasBookmarked = server.viewerHasBookmarked ?? viewerHasBookmarked
        case .reactions:
            reactionGroups = server.reactionGroups ?? reactionGroups
            reactions = server.reactions ?? reactions
        case .poll:
            poll = server.poll ?? poll
        case .deletion:
            break
        }
    }

    mutating func forgetViewer() {
        viewerHasShared = false
        viewerHasBookmarked = false
        reactionGroups = reactionGroups?.map { group in
            var group = group
            group.viewerHasReacted = false
            return group
        }
        poll = poll?.withoutViewer
    }

    private mutating func applyReaction(_ identity: ReactionIdentity, active: Bool) {
        var groups = reactionGroups ?? []
        let matches = groups.indices.filter { groups[$0].matches(identity) }

        if active {
            guard !matches.contains(where: { groups[$0].viewerHasReacted }) else { return }
            // Another spelling of the emoji keeps its own group, because a removal
            // must repeat the spelling that was sent.
            if let index = matches.first(where: { groups[$0].isSpelled(like: identity) }) {
                groups[index].viewerHasReacted = true
                groups[index].totalCount += 1
            } else {
                groups.append(ReactionGroupSnapshot(firstReaction: identity))
            }
            reactions += 1
        } else {
            let reacted = matches.filter { groups[$0].viewerHasReacted }
            guard !reacted.isEmpty else { return }
            for index in reacted {
                groups[index].viewerHasReacted = false
                groups[index].totalCount -= 1
            }
            groups.removeAll { $0.totalCount <= 0 }
            reactions = max(0, reactions - reacted.count)
        }
        reactionGroups = groups
    }
}

private extension ReactionGroupSnapshot {
    /// Mirrors the group IDs built from server responses.
    init(firstReaction identity: ReactionIdentity) {
        switch identity {
        case let .unicode(emoji):
            self.init(
                id: "emoji:\(emoji)",
                emoji: emoji,
                customEmojiName: nil,
                customEmojiImageUrl: nil,
                totalCount: 1,
                viewerHasReacted: true
            )
        case let .custom(id, shortcode, imageURL):
            self.init(
                id: "custom:\(id)",
                emoji: nil,
                customEmojiName: shortcode,
                customEmojiImageUrl: imageURL?.absoluteString,
                totalCount: 1,
                viewerHasReacted: true
            )
        }
    }

    func isSpelled(like identity: ReactionIdentity) -> Bool {
        if case let .unicode(value) = identity { emoji == value } else { true }
    }

    func matches(_ identity: ReactionIdentity) -> Bool {
        if let emoji {
            return ReactionIdentity.unicode(emoji).key == identity.key
        }
        return id == identity.key
    }
}

private extension PollSnapshot {
    /// The server ignores a second vote, so only the first one counts.
    func voting(for indices: [Int]) -> PollSnapshot {
        guard !viewerHasVoted else { return self }
        return replacing(viewerHasVoted: true, voters: voters + 1) { option in
            let isChosen = indices.contains(option.index)
            return Option(
                index: option.index,
                title: option.title,
                votes: option.votes + (isChosen ? 1 : 0),
                viewerHasVoted: isChosen
            )
        }
    }

    var withoutViewer: PollSnapshot {
        replacing(viewerHasVoted: false, voters: voters) { option in
            Option(index: option.index, title: option.title, votes: option.votes, viewerHasVoted: false)
        }
    }

    func replacing(viewerHasVoted: Bool, voters: Int, options transform: (Option) -> Option) -> PollSnapshot {
        PollSnapshot(
            id: id,
            ends: ends,
            closed: closed,
            multiple: multiple,
            viewerHasVoted: viewerHasVoted,
            options: options.map(transform),
            voters: voters
        )
    }
}
