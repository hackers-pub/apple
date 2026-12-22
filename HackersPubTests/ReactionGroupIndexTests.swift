@testable import HackersPub
import Testing

struct ReactionGroupIndexTests {
    @Test func duplicateEmojiGroupsCollapseWithoutLosingSelection() throws {
        let groups = duplicateHeartGroups()

        let indexed = ReactionGroupIndex.standardGroupsByEmoji(groups)
        let reversed = ReactionGroupIndex.standardGroupsByEmoji(Array(groups.reversed()))
        let heart = try #require(indexed["❤️"])

        #expect(indexed.count == 1)
        #expect(heart.totalCount == 7)
        #expect(heart.viewerHasReacted)
        #expect(reversed["❤️"] == heart)

        let variationSelectorCollision = variationSelectorCollisionGroups()
        let canonical = ReactionGroupIndex.standardGroupsByEmoji(variationSelectorCollision)
        let canonicalReversed = ReactionGroupIndex.standardGroupsByEmoji(
            Array(variationSelectorCollision.reversed())
        )
        let canonicalHeart = try #require(canonical["❤️"])

        #expect(canonical.count == 1)
        #expect(canonicalHeart.totalCount == 10)
        #expect(canonicalHeart.viewerHasReacted)
        #expect(canonicalReversed["❤️"] == canonicalHeart)
    }

    @Test func canonicalReactionAggregationIsOrderIndependentAndPreservesViewerMutationToken() {
        let groups = [
            ReactionGroupSnapshot(
                id: "plain-heart",
                emoji: "❤",
                customEmojiName: nil,
                customEmojiImageUrl: nil,
                totalCount: 2,
                viewerHasReacted: false
            ),
            ReactionGroupSnapshot(
                id: "emoji-heart",
                emoji: "❤️",
                customEmojiName: nil,
                customEmojiImageUrl: nil,
                totalCount: 2,
                viewerHasReacted: true
            ),
            ReactionGroupSnapshot(
                id: "duplicate-emoji-heart",
                emoji: "❤️",
                customEmojiName: nil,
                customEmojiImageUrl: nil,
                totalCount: 3,
                viewerHasReacted: false
            )
        ]

        guard let forward = ReactionGroupIndex.standardGroup(matching: "❤️", in: groups),
              let reverse = ReactionGroupIndex.standardGroup(matching: "❤️", in: Array(groups.reversed()))
        else {
            Issue.record("Canonical reaction groups must be present.")
            return
        }

        #expect(forward == reverse)
        #expect(forward.totalCount == 7)
        #expect(forward.emoji == "❤️")
        #expect(forward.viewerHasReacted)
        #expect(ReactionGroupIndex.mutationEmoji(for: "❤️", in: groups) == "❤️")
    }
}

private func duplicateHeartGroups() -> [ReactionGroupSnapshot] {
    [
        ReactionGroupSnapshot(
            id: "first-heart",
            emoji: "❤️",
            customEmojiName: nil,
            customEmojiImageUrl: nil,
            totalCount: 2,
            viewerHasReacted: true
        ),
        ReactionGroupSnapshot(
            id: "second-heart",
            emoji: "❤️",
            customEmojiName: nil,
            customEmojiImageUrl: nil,
            totalCount: 5,
            viewerHasReacted: false
        ),
        ReactionGroupSnapshot(
            id: "custom",
            emoji: nil,
            customEmojiName: "party-parrot",
            customEmojiImageUrl: nil,
            totalCount: 9,
            viewerHasReacted: true
        )
    ]
}

private func variationSelectorCollisionGroups() -> [ReactionGroupSnapshot] {
    [
        ReactionGroupSnapshot(
            id: "plain-heart",
            emoji: "❤",
            customEmojiName: nil,
            customEmojiImageUrl: nil,
            totalCount: 7,
            viewerHasReacted: false
        ),
        ReactionGroupSnapshot(
            id: "emoji-heart",
            emoji: "❤️",
            customEmojiName: nil,
            customEmojiImageUrl: nil,
            totalCount: 3,
            viewerHasReacted: true
        )
    ]
}
