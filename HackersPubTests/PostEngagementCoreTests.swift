import CoreGraphics
@testable import HackersPub
import Testing

struct PostEngagementCoreTests {
    @Test func aBoostSharesTheInteractionStateOfItsOriginal() {
        let original = StubEngagementPost(
            id: "original",
            engagementStats: StubPostEngagementStats(replies: 7, reactions: 8, shares: 9, quotes: 10),
            viewerHasShared: true,
            viewerHasBookmarked: true
        )
        let boost = StubEngagementPost(
            id: "boost",
            sharedPost: original,
            engagementStats: StubPostEngagementStats(replies: 1, reactions: 1, shares: 1, quotes: 1)
        )
        #expect(PostInteractionSeed(post: boost) == PostInteractionSeed(post: original))
        #expect(PostInteractionSeed(post: boost).postID == "original")
        #expect(PostInteractionSeed(post: boost).shares == 9)
    }

    @Test func engagementToolbarGestureDispatchesExactlyOneResolvedAction() {
        var actions: [EngagementToolbarGestureAction] = []

        EngagementToolbarGesturePolicy.dispatch(
            .longPress,
            onTap: { actions.append(.tap) },
            onLongPress: { actions.append(.longPress) }
        )
        #expect(actions == [.longPress])

        actions.removeAll()
        EngagementToolbarGesturePolicy.dispatch(
            .tap,
            onTap: { actions.append(.tap) },
            onLongPress: { actions.append(.longPress) }
        )
        #expect(actions == [.tap])
    }

    @Test func composeSuccessCreatesTypedEventsOnlyForReplies() {
        #expect(PostContentEvent.replyCreated(createdPostID: "note", replyTargetID: nil) == nil)
        #expect(
            PostContentEvent.replyCreated(createdPostID: "reply", replyTargetID: "parent")
                == .replyCreated(parentPostID: "parent", replyPostID: "reply")
        )
    }

    @Test func deferredMenuWorkRunsOnTheMainActor() async {
        await withCheckedContinuation { continuation in
            DeferredMenuMainActor.perform {
                MainActor.preconditionIsolated()
                continuation.resume()
            }
        }
    }

    @Test func engagementToolbarAccessibilityDescribesMetricAndAlternateAction() {
        let metadata = EngagementToolbarAccessibility(
            label: "Shares",
            count: 3,
            alternateActionName: "Show shares"
        )

        #expect(metadata.label == "Shares")
        #expect(metadata.value == "3")
        #expect(metadata.alternateActionName == "Show shares")
        #expect(EngagementToolbarAccessibility.minimumHitSize >= 44)
    }

    @Test func contextMenuWidthUsesTheClosestAvailableContainerScope() {
        #expect(
            ContextMenuWidthResolver.resolve(
                proposedWidth: 180,
                localWidth: 240,
                parentWidth: 320,
                windowWidth: 700
            ) == 180
        )
        #expect(
            ContextMenuWidthResolver.resolve(
                proposedWidth: nil,
                localWidth: 240,
                parentWidth: 320,
                windowWidth: 700
            ) == 240
        )
        #expect(
            ContextMenuWidthResolver.resolve(
                proposedWidth: nil,
                localWidth: 0,
                parentWidth: 320,
                windowWidth: 700
            ) == 320
        )
        #expect(
            ContextMenuWidthResolver.resolve(
                proposedWidth: nil,
                localWidth: 0,
                parentWidth: nil,
                windowWidth: nil
            ) == 1
        )
    }

    @Test(arguments: [
        (CGFloat(260), CGFloat(280)),
        (CGFloat(320), CGFloat(296)),
        (CGFloat(1_024), CGFloat(380))
    ])
    func sneakPeekPreviewWidthFollowsItsWindowWithinReadableBounds(windowWidth: CGFloat, expected: CGFloat) {
        #expect(SneakPeekPreviewLayout.width(inContainerOfWidth: windowWidth) == expected)
    }

    @Test func sneakPeekPreviewWidthFallsBackToTheReadableMaximumWithoutAWindow() {
        #expect(SneakPeekPreviewLayout.width(inContainerOfWidth: nil) == 380)
    }

}
