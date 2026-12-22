import Foundation
@testable import HackersPub
import Testing

struct PostEngagementActionTests {
    private static let member = EngagementState(isAuthenticated: true, canReply: true, canShare: true, canQuote: true)
    private static let guest = EngagementState(isAuthenticated: false, canReply: false, canShare: false, canQuote: false)

    private func action(_ kind: EngagementAction.Kind, in state: EngagementState) -> EngagementAction? {
        EngagementAction.all(in: state).first { $0.kind == kind }
    }

    @Test func membersActAndGuestsSeeLists() {
        let member = EngagementAction.all(in: Self.member)
        #expect(member.map(\.kind) == [.reply, .share, .react, .quote, .bookmark])
        #expect(member.map(\.primary.title) == [
            PostL10n.replyAction, PostL10n.repostAction, ReactionL10n.react, PostL10n.quoteAction, PostL10n.addBookmark
        ])
        #expect(member.map(\.alternate?.title) == [
            nil, PostL10n.viewSharesAction, nil, PostL10n.viewQuotesAction, nil
        ])

        let guest = EngagementAction.all(in: Self.guest)
        #expect(guest.map(\.kind) == [.reply, .share, .react, .quote])
        #expect(guest.map(\.primary.title) == [
            PostL10n.viewRepliesAction, PostL10n.viewSharesAction, ReactionL10n.title, PostL10n.viewQuotesAction
        ])
        #expect((member + guest).allSatisfy { $0.restriction == nil })
        #expect(guest.allSatisfy { $0.alternate == nil })
    }

    @Test func whatTheServerForbidsOnlyShowsListsAndSaysWhy() throws {
        var state = Self.member
        state.canReply = false
        state.canShare = false
        state.canQuote = false
        #expect(!state.mayReply && !state.mayShare && !state.mayQuote)
        for (kind, title, reason) in [
            (EngagementAction.Kind.reply, PostL10n.viewRepliesAction, PostL10n.replyUnavailable),
            (.share, PostL10n.viewSharesAction, PostL10n.repostUnavailable),
            (.quote, PostL10n.viewQuotesAction, PostL10n.quoteUnavailable)
        ] {
            let action = try #require(action(kind, in: state))
            #expect(action.primary.title == title)
            #expect(action.alternate == nil)
            #expect(action.restriction == reason)
        }
        #expect(action(.react, in: state)?.restriction == nil)
        #expect(action(.bookmark, in: state)?.restriction == nil)
    }

    @Test func aRepostCanBeTakenBackEvenIfSharingIsNowForbidden() {
        var state = Self.member
        state.canShare = false
        state.hasShared = true
        #expect(state.mayShare)
        #expect(action(.share, in: state)?.primary.title == PostL10n.undoRepostAction)
        #expect(action(.share, in: state)?.restriction == nil)
    }

    @Test func activeActionsDifferInMoreThanColor() throws {
        var active = Self.member
        active.hasShared = true
        active.hasReacted = true
        active.hasBookmarked = true
        for kind in [EngagementAction.Kind.share, .react, .bookmark] {
            let before = try #require(action(kind, in: Self.member))
            let after = try #require(action(kind, in: active))
            #expect(!before.isActive && after.isActive)
            #expect(before.primary.systemImage != after.primary.systemImage)
        }
        #expect(action(.share, in: active)?.primary.title == PostL10n.undoRepostAction)
        #expect(action(.bookmark, in: active)?.primary.title == PostL10n.removeBookmark)
    }

    @Test func swappedGesturesSwapTheLabels() {
        var state = Self.member
        state.swapsShareGestures = true
        state.swapsQuoteGestures = true
        #expect(action(.share, in: state)?.primary.title == PostL10n.viewSharesAction)
        #expect(action(.share, in: state)?.alternate?.title == PostL10n.repostAction)
        #expect(action(.quote, in: state)?.primary.title == PostL10n.viewQuotesAction)
        #expect(action(.quote, in: state)?.alternate?.title == PostL10n.quoteAction)
        #expect(PostL10n.repostAction != PostL10n.shareLinkAction)
    }

    @Test func postsAreCalledWhatTheyAre() {
        let poll = PollSnapshot(
            id: "poll", ends: "", closed: false, multiple: false, viewerHasVoted: false, options: [], voters: 0
        )
        let article = StubEngagementPost(id: "article", isArticle: true)
        #expect(PostKind(StubEngagementPost(id: "note")) == .note)
        #expect(PostKind(article) == .article)
        #expect(PostKind(StubEngagementPost(id: "question", poll: poll)) == .post)
        #expect(PostKind(StubEngagementPost(id: "boost", sharedPost: article)) == .article)

        for texts in [
            PostKind.allCases.map(\.deleteAction), PostKind.allCases.map(\.deleteQuestion),
            PostKind.allCases.map(\.repostQuestion), PostKind.allCases.map(\.undoRepostQuestion)
        ] {
            #expect(Set(texts).count == 3)
        }
    }

    @Test(arguments: [
        (PostVisibilityKind.public, false, "globe"), (.unlisted, false, "lock.open"), (.followers, true, "lock.fill"),
        (.direct, true, "envelope.fill"), (.none, true, "lock.fill"), (.unknown("CIRCLE"), false, "questionmark")
    ])
    func visibilityIsMarked(visibility: PostVisibilityKind, isRestricted: Bool, image: String) {
        #expect(visibility.isRestricted == isRestricted)
        #expect(visibility.systemImage == image)
        #expect(!visibility.accessibilityLabel.contains("CIRCLE"))
    }
}
