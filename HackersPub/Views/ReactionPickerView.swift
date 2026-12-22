import Foundation

let supportedReactionEmojis = ["❤️", "🎉", "😂", "😲", "🤔", "😢", "👀"]

enum ReactionL10n {
    static let title = NSLocalizedString("reaction.title", comment: "Reactions title")
    static let signInRequired = NSLocalizedString(
        "reaction.error.signInRequired",
        comment: "Sign in required to react message"
    )
    static let close = NSLocalizedString("reaction.action.close", comment: "Close reaction picker")
    static let react = NSLocalizedString("reaction.action.react", comment: "Opens the reaction picker")
    static let addFormat = NSLocalizedString("reaction.action.addFormat", comment: "Adds a reaction; %@ is an emoji")
    static let removeFormat = NSLocalizedString(
        "reaction.action.removeFormat",
        comment: "Removes the viewer's reaction; %@ is an emoji"
    )
    static let reactedWithFormat = NSLocalizedString(
        "reaction.reactors.titleFormat",
        comment: "Navigation title format for reacted users list"
    )
}

struct ReactionGroupSnapshot: Identifiable, Hashable {
    let id: String
    let emoji: String?
    let customEmojiName: String?
    let customEmojiImageUrl: String?
    var totalCount: Int
    var viewerHasReacted: Bool
}

extension ReactionIdentity {
    /// The emoji, or the shortcode of a custom one.
    var name: String {
        switch self {
        case let .unicode(emoji): emoji
        case let .custom(_, shortcode, _): shortcode
        }
    }
}

extension ReactionGroupSnapshot {
    /// `nil` for a group that names no emoji.
    var reaction: ReactionIdentity? {
        if let emoji {
            return .unicode(emoji)
        }
        let prefix = "custom:"
        guard id.hasPrefix(prefix) else { return nil }
        return .custom(
            id: String(id.dropFirst(prefix.count)),
            shortcode: customEmojiName ?? "",
            imageURL: customEmojiImageUrl.flatMap(URL.init(string:))
        )
    }
}

enum ReactionGroupIndex {
    /// Reactions outside the picker's own emoji that the viewer can add or take back.
    /// The server accepts any custom emoji, but no other standard ones.
    static func otherGroups(in groups: [ReactionGroupSnapshot]) -> [ReactionGroupSnapshot] {
        let supported = Set(supportedReactionEmojis.map(canonicalEmojiKey))
        return groups.filter { group in
            guard let emoji = group.emoji else { return group.reaction != nil }
            return group.viewerHasReacted && !supported.contains(canonicalEmojiKey(emoji))
        }
    }

    static func viewerHasReacted(
        with reaction: ReactionIdentity,
        in groups: [ReactionGroupSnapshot]
    ) -> Bool {
        switch reaction {
        case let .unicode(emoji): viewerHasReacted(to: emoji, in: groups)
        case .custom: groups.contains { $0.id == reaction.key && $0.viewerHasReacted }
        }
    }

    static func standardGroupsByEmoji(
        _ groups: [ReactionGroupSnapshot]
    ) -> [String: ReactionGroupSnapshot] {
        let rawGroups = aggregateRawEmojiGroups(groups)
        return Dictionary(grouping: rawGroups, by: { canonicalEmojiKey($0.emoji ?? "") })
            .mapValues(mergeCanonicalVariants)
    }

    static func viewerHasReacted(
        to emoji: String,
        in groups: [ReactionGroupSnapshot]
    ) -> Bool {
        standardGroup(matching: emoji, in: groups)?.viewerHasReacted == true
    }

    static func standardGroup(
        matching emoji: String,
        in groups: [ReactionGroupSnapshot]
    ) -> ReactionGroupSnapshot? {
        standardGroupsByEmoji(groups)[canonicalEmojiKey(emoji)]
    }

    static func mutationEmoji(
        for emoji: String,
        in groups: [ReactionGroupSnapshot]
    ) -> String {
        standardGroup(matching: emoji, in: groups)?.emoji ?? emoji
    }

    private static func canonicalEmojiKey(_ emoji: String) -> String {
        let key = removingPresentationSelectors(from: emoji)
        return supportedReactionEmojis.first {
            removingPresentationSelectors(from: $0) == key
        } ?? key
    }

    private static func removingPresentationSelectors(from emoji: String) -> String {
        emoji
            .replacingOccurrences(of: "\u{FE0E}", with: "")
            .replacingOccurrences(of: "\u{FE0F}", with: "")
    }

    private static func aggregateRawEmojiGroups(
        _ groups: [ReactionGroupSnapshot]
    ) -> [ReactionGroupSnapshot] {
        let grouped = Dictionary(grouping: groups.compactMap { group -> ReactionGroupSnapshot? in
            group.emoji == nil ? nil : group
        }, by: { $0.emoji ?? "" })
        return grouped.keys.sorted().compactMap { rawEmoji in
            grouped[rawEmoji].map(mergeExactRawVariants)
        }
    }

    private static func mergeExactRawVariants(
        _ variants: [ReactionGroupSnapshot]
    ) -> ReactionGroupSnapshot {
        var merged = variants.sorted(by: rawVariantSort)[0]
        merged.totalCount = variants.reduce(0) { $0 + max(0, $1.totalCount) }
        merged.viewerHasReacted = variants.contains(where: \.viewerHasReacted)
        return merged
    }

    private static func mergeCanonicalVariants(
        _ variants: [ReactionGroupSnapshot]
    ) -> ReactionGroupSnapshot {
        let sorted = variants.sorted(by: rawVariantSort)
        let viewerVariants = sorted.filter(\.viewerHasReacted)
        var merged = (viewerVariants.first ?? sorted[0])
        merged.totalCount = sorted.reduce(0) { $0 + max(0, $1.totalCount) }
        merged.viewerHasReacted = !viewerVariants.isEmpty
        return merged
    }

    private static func rawVariantSort(
        _ lhs: ReactionGroupSnapshot,
        _ rhs: ReactionGroupSnapshot
    ) -> Bool {
        let lhsEmoji = lhs.emoji ?? ""
        let rhsEmoji = rhs.emoji ?? ""
        if lhsEmoji != rhsEmoji {
            return lhsEmoji < rhsEmoji
        }
        return lhs.id < rhs.id
    }
}

protocol ReactionCapablePostProtocol {
    var reactionGroupsSnapshot: [ReactionGroupSnapshot] { get }
}
