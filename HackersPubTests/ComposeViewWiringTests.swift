import Foundation
@testable import HackersPub
import Testing

struct ComposeViewWiringTests {
    @Test("POST-11: successful replies publish one typed event while posts refresh timelines")
    func successfulRepliesPublishTypedEventWhilePostsRefreshTimeline() throws {
        let source = try composeViewSource()
        let snapshot = try #require(
            source.block(after: "private func makePreparedNoteSubmission(")
        )
        let submit = try #require(snapshot.block(after: "let submit:"))
        let post = try #require(source.block(after: "private func post("))
        let replyEventBranch = try #require(
            post.block(after: "if let event = PostContentEvent.replyCreated(")
        )

        #expect(submit.contains("case let .created(id: noteID)"))
        #expect(submit.contains("return .created(noteID: noteID)"))
        #expect(snapshot.contains("replyTargetID: preparedReplyTargetID"))
        #expect(post.contains("case let .created(noteID) = result"))
        #expect(post.contains("replyTargetID: prepared.value.replyTargetID"))
        #expect(post.occurrences(of: "PostContentEventCenter.publish(") == 1)
        #expect(post.occurrences(of: "Notification.Name(\"RefreshTimeline\")") == 1)
        #expect(replyEventBranch.contains("PostContentEventCenter.publish(event)"))
        #expect(!replyEventBranch.contains("RefreshTimeline"))
        #expect(
            post.range(
                of: #"PostContentEventCenter\.publish\(event\)\s*\}\s*else\s*\{\s*NotificationCenter\.default\.post"#,
                options: .regularExpression
            ) != nil
        )
    }

    private func composeViewSource() throws -> String {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sourceURL = repositoryRoot
            .appendingPathComponent("HackersPub")
            .appendingPathComponent("Views")
            .appendingPathComponent("ComposeView.swift")

        return try String(contentsOf: sourceURL, encoding: .utf8)
    }
}

private extension String {
    func occurrences(of needle: String) -> Int {
        components(separatedBy: needle).count - 1
    }

    func block(after marker: String) -> String? {
        guard let markerRange = range(of: marker) else {
            return nil
        }

        let openingBrace: String.Index
        if marker.hasSuffix("{") {
            openingBrace = index(before: markerRange.upperBound)
        } else if let nextBrace = self[markerRange.upperBound...].firstIndex(of: "{") {
            openingBrace = nextBrace
        } else {
            return nil
        }

        var depth = 0
        var index = openingBrace
        while index < endIndex {
            switch self[index] {
            case "{":
                depth += 1
            case "}":
                depth -= 1
                if depth == 0 {
                    return String(self[openingBrace ... index])
                }
            default:
                break
            }
            index = self.index(after: index)
        }
        return nil
    }
}
