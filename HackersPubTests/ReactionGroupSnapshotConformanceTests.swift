import Apollo
@testable import HackersPub
import Testing

struct ReactionGroupSnapshotConformanceTests {
    private let reactionGroups = [
        PostJSON.emojiGroup,
        #"{"__typename": "UnknownReactionGroup"}"#,
        PostJSON.customGroup
    ].joined(separator: ", ")

    @Test func postReactionsPreserveSnapshotSemantics() async throws {
        let post = try await HackersPub.PostFields(
            data: PostJSON.object(PostJSON.post(id: "post", reactionGroups: reactionGroups))
        )
        #expect(post.reactionGroupsSnapshot == expectedSnapshots)
    }

    @Test func boostedPostReactionsPreserveSnapshotSemantics() async throws {
        let original = PostJSON.post(id: "original", reactionGroups: reactionGroups, sharedPost: nil)
        let post = try await HackersPub.PostFields(
            data: PostJSON.object(PostJSON.post(id: "boost", sharedPost: original))
        )
        #expect(post.sharedPost?.reactionGroupsSnapshot == expectedSnapshots)
        #expect(post.reactionGroupsSnapshot.isEmpty)
    }

    private var expectedSnapshots: [ReactionGroupSnapshot] {
        [
            ReactionGroupSnapshot(
                id: "emoji:🎉",
                emoji: "🎉",
                customEmojiName: nil,
                customEmojiImageUrl: nil,
                totalCount: 7,
                viewerHasReacted: true
            ),
            ReactionGroupSnapshot(
                id: "custom:party-parrot",
                emoji: nil,
                customEmojiName: "party_parrot",
                customEmojiImageUrl: "https://example.com/party-parrot.png",
                totalCount: 2,
                viewerHasReacted: false
            )
        ]
    }
}
