import Foundation
@testable import HackersPub
import Testing

struct ComposeMentionSupportTests {
    @Test func findsLocalAndFederatedMentionsAtTheCaret() {
        let local = ComposeMentionSupport.activeMention(
            in: "Hello @alice",
            selectedRange: NSRange(location: 12, length: 0)
        )
        let federated = ComposeMentionSupport.activeMention(
            in: "Hello @alice@example.com",
            selectedRange: NSRange(location: 24, length: 0)
        )

        #expect(local?.query == "alice")
        #expect(local?.range == NSRange(location: 6, length: 6))
        #expect(federated?.query == "alice@example.com")
        #expect(federated?.range == NSRange(location: 6, length: 18))
    }

    @Test func rejectsEmailLikeAndSelectedTextTriggers() {
        #expect(
            ComposeMentionSupport.activeMention(
                in: "mail@example",
                selectedRange: NSRange(location: 12, length: 0)
            ) == nil
        )
        #expect(
            ComposeMentionSupport.activeMention(
                in: "Hello @alice",
                selectedRange: NSRange(location: 12, length: 1)
            ) == nil
        )
    }

    @Test func replacementRangeConsumesExistingWhitespaceAfterTheMention() {
        let content = "Hi @alice   world"
        let mention = ComposeMentionMatch(
            query: "alice",
            range: NSRange(location: 3, length: 6)
        )

        let range = ComposeMentionSupport.replacementRange(
            in: content,
            mention: mention
        )

        #expect(range == NSRange(location: 3, length: 9))
    }

    @Test func replacementRangePreservesNewlineImmediatelyAfterMention() throws {
        let content = "Hello @ali\nNext"
        let mention = try #require(
            ComposeMentionSupport.activeMention(
                in: content,
                selectedRange: NSRange(location: 10, length: 0)
            )
        )

        let range = ComposeMentionSupport.replacementRange(
            in: content,
            mention: mention
        )

        #expect(range == NSRange(location: 6, length: 4))
        let updated = (content as NSString).replacingCharacters(in: range, with: "@alice ")
        #expect(updated == "Hello @alice \nNext")
    }

    @Test func replacementRangeConsumesSpacesWhilePreservingTrailingNewlines() throws {
        let content = "Hello @ali   \n\nNext"
        let mention = try #require(
            ComposeMentionSupport.activeMention(
                in: content,
                selectedRange: NSRange(location: 10, length: 0)
            )
        )

        let range = ComposeMentionSupport.replacementRange(
            in: content,
            mention: mention
        )

        #expect(range == NSRange(location: 6, length: 7))
        let updated = (content as NSString).replacingCharacters(in: range, with: "@alice ")
        #expect(updated == "Hello @alice \n\nNext")
    }

    @Test func replacementRangeWithMidHandleCaretPreservesFollowingNewline() throws {
        let content = "@alice\nNext"
        let mention = try #require(
            ComposeMentionSupport.activeMention(
                in: content,
                selectedRange: NSRange(location: 3, length: 0)
            )
        )

        let range = ComposeMentionSupport.replacementRange(
            in: content,
            mention: mention
        )

        #expect(range == NSRange(location: 0, length: 6))
        let updated = (content as NSString).replacingCharacters(in: range, with: "@alice@example.com ")
        #expect(updated == "@alice@example.com \nNext")
    }

    @Test func replacementRangePreservesCarriageReturnLineBreaks() throws {
        let content = "Hello @ali \r\nNext"
        let mention = try #require(
            ComposeMentionSupport.activeMention(
                in: content,
                selectedRange: NSRange(location: 10, length: 0)
            )
        )

        let range = ComposeMentionSupport.replacementRange(
            in: content,
            mention: mention
        )

        #expect(range == NSRange(location: 6, length: 5))
        let updated = (content as NSString).replacingCharacters(in: range, with: "@alice ")
        #expect(updated == "Hello @alice \r\nNext")
    }
}
