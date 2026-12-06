import Foundation
import Testing

struct PostEngagementProductionWiringTests {
    @Test func postAndDetailViewsUseSharedDisplayedPostEngagementState() throws {
        let postView = try source(named: "HackersPub/Views/PostView.swift")
        let detailView = try source(named: "HackersPub/Views/PostDetailView.swift")

        #expect(postView.contains("@State private var engagementState: PostEngagementState"))
        #expect(postView.contains("PostEngagementState(post: post)"))
        #expect(postView.contains("private var engagementTargetID: String"))
        #expect(postView.contains("postID: engagementTargetID"))
        #expect(postView.contains("replyToPostId: engagementTargetID"))
        #expect(postView.contains("quotedPostId: engagementTargetID"))
        #expect(postView.contains("PostDetailView(postId: engagementTargetID)"))

        #expect(detailView.contains("@State private var engagementState: PostEngagementState?"))
        #expect(detailView.contains("reconcileEngagementState(with: fetchedPost)"))
        #expect(detailView.contains("private var engagementTargetID: String"))
        #expect(detailView.contains("postID: engagementTargetID"))
        #expect(detailView.contains("replyToPostId: engagementTargetID"))
        #expect(detailView.contains("quotedPostId: engagementTargetID"))
    }

    @Test func detailReplyRequestsKeepTheDisplayedThreadTargetAcrossTheFetch() throws {
        let detailView = try source(named: "HackersPub/Views/PostDetailView.swift")
        let loadMore = try detailMethod("loadMoreReplies", in: detailView)
        let refresh = try detailMethod("refreshReplies", in: detailView)

        for (method, cursor, updateMarker) in [
            (loadMore, ".some(cursor)", "replyEdges.append("),
            (refresh, "nil", "replyEdges =")
        ] {
            let capture = try #require(method.range(of: "let targetID = engagementTargetID"))
            let query = try #require(method[capture.upperBound...].range(
                of: "PostDetailQuery(id: targetID, repliesAfter: \(cursor))"
            ))
            let targetCheck = try #require(method[query.upperBound...].range(
                of: "guard targetID == engagementTargetID else { return }"
            ))
            let update = try #require(method.range(of: updateMarker))
            #expect(targetCheck.upperBound < update.lowerBound)
        }
        let graphQLErrorCheck = try #require(loadMore.range(of: "if let errors = response.errors, !errors.isEmpty"))
        let errorReturn = try #require(loadMore[graphQLErrorCheck.upperBound...].range(of: "return"))
        let append = try #require(loadMore.range(of: "replyEdges.append("))
        #expect(errorReturn.upperBound < append.lowerBound)
    }

    @Test func detailRepostLoadsOriginalRepliesAfterReconcilingEngagement() throws {
        let detailView = try source(named: "HackersPub/Views/PostDetailView.swift")
        for name in ["fetchPost", "refreshPost"] {
            let method = try detailMethod(name, in: detailView)
            let reconciliation = try #require(method.range(of: "reconcileEngagementState(with: fetchedPost)"))
            let directPost = try #require(method.range(of: "if fetchedPost.sharedPost == nil {"))
            let repost = try #require(method[directPost.upperBound...].range(of: "} else {"))

            #expect(reconciliation.upperBound < directPost.lowerBound)
            let directReplies = method[directPost.upperBound..<repost.lowerBound]
            #expect(directReplies.contains("replyEdges = fetchedPost.replies.edges"))
            #expect(method[repost.upperBound...].contains("await refreshReplies()"))
            #expect(!method[repost.upperBound...].contains("fetchedPost.replies"))
        }
    }

    @Test func detailDoesNotMarkCancelledInitialRepostLoadAsLoaded() throws {
        let detailView = try source(named: "HackersPub/Views/PostDetailView.swift")
        let fetch = try detailMethod("fetchPost", in: detailView)
        let refresh = try #require(fetch.range(of: "await refreshReplies()"))
        let cancellation = try #require(fetch[refresh.upperBound...].range(of: "try Task.checkCancellation()"))
        let loadedID = try #require(fetch.range(of: "loadedPostID = postId"))

        #expect(cancellation.upperBound < loadedID.lowerBound)
        #expect(detailView.contains(".task(id: postId)"))
        #expect(detailView.contains("guard post == nil || loadedPostID != postId else { return }"))
    }

    @Test func detailShareToggleAsksForConfirmationWhenConfigured() throws {
        let detailView = try source(named: "HackersPub/Views/PostDetailView.swift")
        let accessAction = try detailMethod("performShareAccessAction", in: detailView)
        let request = try detailMethod("requestShareToggle", in: detailView)

        #expect(accessAction.contains("case .toggleShare:\n            requestShareToggle()"))
        #expect(!accessAction.contains("performShareToggle()"))
        #expect(request.contains("guard engagementState?.isSharing != true else { return }"))
        #expect(request.contains("if confirmBeforeShare {\n            showingShareConfirmation = true"))
    }

    private func detailMethod(_ name: String, in source: String) throws -> Substring {
        let declaration = try #require(source.range(of: "private func \(name)("))
        let body = source[declaration.upperBound...]
        let nextMethod = body.range(of: "\n    private func ")
        return body[..<(nextMethod?.lowerBound ?? body.endIndex)]
    }

    private func source(named relativePath: String) throws -> String {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: repositoryRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }
}
