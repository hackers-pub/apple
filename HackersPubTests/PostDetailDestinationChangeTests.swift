@testable import HackersPub
import Foundation
import Testing

/// FUN-20 / F18: a mounted post detail must not keep showing, or delete, a post loaded for an
/// earlier destination after its `postId` changes.
struct PostDetailDestinationChangeTests {
    @Test func destinationChangeDiscardsContentLoadedForAnotherDestination() {
        #expect(PostDetailDestinationPolicy.requiresReset(contentDestinationID: "A", destinationPostID: "B"))
        #expect(!PostDetailDestinationPolicy.requiresReset(contentDestinationID: "A", destinationPostID: "A"))
        #expect(!PostDetailDestinationPolicy.requiresReset(contentDestinationID: nil, destinationPostID: "B"))
    }

    @Test func deletionTargetIsTheDisplayedPostCapturedAtRequestTime() throws {
        let target = try #require(
            PostDetailDeletionTarget(displayedPostID: "A", contentDestinationID: "A", destinationPostID: "A")
        )
        #expect(target.postID == "A")
        #expect(target.isCurrent(displayedPostID: "A", contentDestinationID: "A", destinationPostID: "A"))
    }

    @Test func deletionIsRefusedWhenDisplayedPostBelongsToAnotherDestination() {
        // A is still displayed while destination B loads: nothing may be deleted.
        let staleDisplay = PostDetailDeletionTarget(
            displayedPostID: "A", contentDestinationID: "A", destinationPostID: "B"
        )
        let nothingDisplayed = PostDetailDeletionTarget(
            displayedPostID: nil, contentDestinationID: nil, destinationPostID: "B"
        )
        #expect(staleDisplay == nil)
        #expect(nothingDisplayed == nil)
    }

    @Test func confirmedDeletionIsRefusedOnceTheDestinationChanged() throws {
        let target = try #require(
            PostDetailDeletionTarget(displayedPostID: "A", contentDestinationID: "A", destinationPostID: "A")
        )
        // Destination switched to B before confirmation; A not yet reset.
        #expect(!target.isCurrent(displayedPostID: "A", contentDestinationID: "A", destinationPostID: "B"))
        // B loaded and displayed.
        #expect(!target.isCurrent(displayedPostID: "B", contentDestinationID: "B", destinationPostID: "B"))
        // A reset while B loads.
        #expect(!target.isCurrent(displayedPostID: nil, contentDestinationID: nil, destinationPostID: "B"))
    }

    @Test func detailViewResetsPerDestinationStateBeforeFetching() throws {
        let source = try Self.detailSource()
        let task = try #require(Self.block(after: ".task(id: postId)", in: source))
        let prepare = try #require(task.range(of: "prepareForDestination(postId)"))
        let fetch = try #require(task.range(of: "await fetchPost()"))
        #expect(prepare.upperBound < fetch.lowerBound)

        let prepareBody = try #require(Self.block(after: "private func prepareForDestination(", in: source))
        #expect(prepareBody.contains("PostDetailDestinationPolicy.requiresReset("))
        #expect(prepareBody.contains("resetDestinationState(for: destinationPostID)"))

        let reset = try #require(Self.block(after: "private func resetDestinationState(", in: source))
        for clearing in [
            "post = nil",
            "loadedPostID = nil",
            "contentDestinationID = nil",
            "isLoading = true",
            "failureState = PostDetailFailureState()",
            "resetReplies()",
            "engagementState = nil",
            "reactionInfoState = ReactionInfoLoadState()",
            "reactionCoordinator?.reset(targetPostID: destinationPostID)",
            "sharesState.reset(loader: Self.sharesLoader(for: destinationPostID))",
            "quotesState.reset(loader: Self.quotesLoader(for: destinationPostID))",
            "pendingDeletion = nil",
            "showingDeleteConfirmation = false"
        ] {
            #expect(reset.contains(clearing), "resetDestinationState must perform \(clearing)")
        }
    }

    @Test func detailViewDeletesOnlyTheCapturedDisplayedPost() throws {
        let source = try Self.detailSource()
        #expect(!source.contains("DeletePostMutation(id: postId)"))

        let request = try #require(Self.block(after: "private func requestDeletePost(", in: source))
        let capture = try #require(request.range(of: "PostDetailDeletionTarget("))
        let confirm = try #require(request.range(of: "showingDeleteConfirmation = true"))
        #expect(request.contains("displayedPostID: post.id"))
        #expect(request.contains("pendingDeletion = target"))
        #expect(capture.upperBound < confirm.lowerBound)

        let delete = try #require(Self.block(after: "private func deletePost(", in: source))
        let guardCurrent = try #require(delete.range(of: "guard isCurrentDeletionTarget(target) else { return }"))
        let mutation = try #require(delete.range(of: "DeletePostMutation(id: target.postID)"))
        #expect(guardCurrent.upperBound < mutation.lowerBound)
        #expect(delete.contains(".postDeleted(postID: target.postID)"))
    }

    private static func detailSource() throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try String(
            contentsOf: root.appendingPathComponent("HackersPub/Views/PostDetailView.swift"),
            encoding: .utf8
        )
    }

    private static func block(after marker: String, in source: String) -> String? {
        guard let markerRange = source.range(of: marker),
              let openingBrace = source[markerRange.upperBound...].firstIndex(of: "{")
        else {
            return nil
        }
        var depth = 0
        var index = openingBrace
        while index < source.endIndex {
            switch source[index] {
            case "{": depth += 1
            case "}":
                depth -= 1
                if depth == 0 { return String(source[openingBrace ... index]) }
            default: break
            }
            index = source.index(after: index)
        }
        return nil
    }
}
