@testable import HackersPub
import Testing

struct ActorProfileDeletionFenceTests {
    @Test func latePagesCannotRestoreDeletedPostsOrSharesDisplayingThem() {
        let stats = StubPostEngagementStats(replies: 0, reactions: 0, shares: 0, quotes: 0)
        let deletedPost = StubEngagementPost(id: "deleted-post", engagementStats: stats)
        let survivingPost = StubEngagementPost(id: "surviving-post", engagementStats: stats)
        let shareOfDeletedPost = StubEngagementPost(
            id: "share-of-deleted-post",
            sharedPost: deletedPost,
            engagementStats: stats
        )
        let deletedShare = StubEngagementPost(
            id: "deleted-share",
            sharedPost: survivingPost,
            engagementStats: stats
        )
        let survivingShare = StubEngagementPost(
            id: "surviving-share",
            sharedPost: survivingPost,
            engagementStats: stats
        )

        let visiblePosts = ActorProfilePostDeletionFence.filter(
            [deletedPost, survivingPost, shareOfDeletedPost, deletedShare, survivingShare],
            deletedPostIDs: [deletedPost.id, deletedShare.id]
        )

        #expect(visiblePosts.map(\.id) == [survivingPost.id, survivingShare.id])
    }
}
