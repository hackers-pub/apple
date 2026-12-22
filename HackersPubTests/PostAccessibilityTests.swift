@_spi(Internal) import Apollo
@_spi(Internal) import ApolloAPI
import Foundation
@testable import HackersPub
import SwiftUI
import Testing
import UIKit

@MainActor
@Suite("Post accessibility", .serialized)
struct PostAccessibilityTests {
    private nonisolated static let minimumTarget = 43.99
    private nonisolated static let textSizes: [UIContentSizeCategory] = [.large, .accessibilityExtraExtraExtraLarge]

    private func bar(
        _ state: EngagementState,
        perform: @escaping (EngagementAction.Kind, EngagementGesture) -> Void = { _, _ in }
    ) -> EngagementBarLayout {
        EngagementBarLayout(
            actions: EngagementAction.all(in: state),
            menu: PostMenuContent(shareURL: URL(string: "https://example.com/post")),
            showsZeroCounts: true,
            perform: perform,
            run: { _ in }
        )
    }

    private func state(count: Int = 0) -> EngagementState {
        EngagementState(
            isAuthenticated: true,
            canReply: true,
            canShare: true,
            canQuote: true,
            hasShared: true,
            replies: count,
            shares: count,
            reactions: count,
            quotes: count
        )
    }

    private func spoken(_ host: PostViewHost) -> [String] {
        host.elements.compactMap { $0.accessibilityLabel }
    }

    @Test("Buttons say what they do, how often it was done and whether you did it")
    func barSpeaks() async throws {
        var performed: [String] = []
        let host = try PostViewHost(
            bar(state(count: 1234)) { performed.append("\($0) \($1)") },
            width: 390
        )
        defer { host.close() }
        try await host.settle { host.element(id: "post.action.share") != nil }

        let share = try #require(host.element(id: "post.action.share"))
        #expect(share.accessibilityLabel == PostL10n.undoRepostAction)
        #expect(share.accessibilityValue == 1234.formatted())
        #expect(share.accessibilityTraits.isSuperset(of: [.button, .selected]))
        let reply = try #require(host.element(id: "post.action.reply"))
        #expect(!reply.accessibilityTraits.contains(.selected))
        #expect(host.element(id: "post.moreActions")?.accessibilityLabel == ReportL10n.moreActions)

        #expect(share.accessibilityActivate())
        let alternate = try #require(share.accessibilityCustomActions?.first { $0.name == PostL10n.viewSharesAction })
        _ = alternate.actionHandler?(alternate)
        #expect(performed == ["share tap", "share longPress"])
    }

    @Test("Every bar button is large enough and inside the row", arguments: [288.0, 343.0, 700.0], textSizes)
    func barFits(width: Double, textSize: UIContentSizeCategory) async throws {
        for count in [0, 987_654] {
            let host = try PostViewHost(bar(state(count: count)), width: width, textSize: textSize)
            defer { host.close() }
            try await host.settle { host.element(id: "post.moreActions") != nil }

            let frames = host.buttons.map(\.accessibilityFrame).sorted { $0.minX < $1.minX }
            #expect(frames.count >= 2)
            #expect(frames.allSatisfy { $0.width >= Self.minimumTarget && $0.height >= Self.minimumTarget })
            #expect(try #require(frames.last).maxX - #require(frames.first).minX <= width + 0.5)
            #expect(zip(frames, frames.dropFirst()).allSatisfy { $0.maxX <= $1.minX + 0.5 })
            if width >= 343, textSize == .large, count == 0 {
                #expect(frames.count == 6)
            }
        }
    }

    @Test("A row hides sensitive text until asked, and its buttons are labelled and large", arguments: textSizes)
    func sensitiveRow(textSize: UIContentSizeCategory) async throws {
        let quote = StubPostQuote(
            id: "quote", name: nil, published: "2026-07-12T00:00:00Z", content: "<p>Quoted secret</p>",
            summary: nil, excerpt: "", url: nil, sensitive: true, visibility: .public, actor: StubPostActor(), media: []
        )
        let original = StubEngagementPost(
            id: "original", name: "Hidden title", content: "<p>Hidden body</p>", summary: "Spoiler",
            quotedPost: quote, sensitive: true, visibility: .followers
        )
        let host = try PostViewHost(
            PostView(
                post: StubEngagementPost(id: "boost", sharedPost: original),
                enableSneakPeek: true,
                contentRenderMode: .lightweightText
            ),
            width: 343,
            textSize: textSize
        )
        defer { host.close() }
        let show = NSLocalizedString("sensitive.post.show", comment: "")
        let hidden = ["Hidden title", "Hidden body", "Quoted secret"]
        func spoken() -> String {
            self.spoken(host).joined(separator: "|")
        }

        try await host.settle { host.element(label: show) != nil }
        #expect(spoken().contains("Spoiler"))
        #expect(hidden.allSatisfy { !spoken().contains($0) })
        #expect(spoken().contains(PostVisibilityKind.followers.accessibilityLabel))
        for button in host.buttons {
            let name = button.accessibilityLabel ?? ""
            #expect(!name.isEmpty)
            #expect(button.accessibilityFrame.height >= Self.minimumTarget, "\(name)")
            #expect(button.accessibilityFrame.width >= Self.minimumTarget, "\(name)")
        }
        let author = host.buttons.filter { $0.accessibilityLabel?.contains("@actor@example.com") == true }
        #expect(author.count == 2, "The original's author and the quoted author, each one button")

        #expect(host.element(label: show)?.accessibilityActivate() == true)
        try await host.settle { spoken().contains("Hidden body") }
        #expect(spoken().contains("Hidden title"))
        #expect(!spoken().contains("Quoted secret"), "The quoted post has a warning of its own")
    }

    @Test("The flags of a boost's original decide, and VoiceOver hears why")
    func restrictedBoost() async throws {
        let original = StubEngagementPost(id: "original", viewerCanInteract: false)
        let host = try PostViewHost(
            PostEngagementBar(
                post: StubEngagementPost(id: "boost", sharedPost: original),
                showsZeroCounts: true,
                onViewReplies: {}
            ),
            width: 361
        )
        defer { host.close() }
        try await host.settle { host.element(id: "post.action.quote") != nil }
        let share = try #require(host.element(id: "post.action.share"))
        #expect(share.accessibilityLabel == PostL10n.viewSharesAction)
        #expect(share.accessibilityHint == PostL10n.repostUnavailable)
        #expect(host.element(id: "post.action.reply")?.accessibilityHint == PostL10n.replyUnavailable)
        #expect(host.element(id: "post.action.quote")?.accessibilityHint == PostL10n.quoteUnavailable)
    }

    private func quote(content: String = "<p>Quoted text</p>") -> StubPostQuote {
        StubPostQuote(
            id: "hidden-quote", name: "Title", published: "2026-07-12T00:00:00Z", content: content,
            summary: nil, excerpt: "", url: nil, sensitive: false, visibility: .public, actor: StubPostActor(), media: []
        )
    }

    @Test("A quoted post gives way to a placeholder when its author is blocked or it is deleted", arguments: [true, false])
    func unavailableQuote(isBlocked: Bool) async throws {
        let relationships = ActorRelationshipCoordinator(service: NoRelationshipService())
        let host = try PostViewHost(
            QuotedPostCard(quotedPost: quote(), contentRenderMode: .lightweightText, relationships: relationships),
            width: 343
        )
        defer { host.close() }
        try await host.settle { host.element(label: "Title") != nil }
        #expect(host.element(label: PostL10n.postUnavailable) == nil)

        if isBlocked {
            relationships.seed(.blocked(actorID: "actor"), generation: relationships.beginFetch())
        } else {
            PostContentEventCenter.publish(.postDeleted(postID: "another-quote"))
            PostContentEventCenter.publish(.postDeleted(postID: "hidden-quote"))
        }
        try await host.settle { host.element(label: PostL10n.postUnavailable) != nil }
        #expect(host.elements.count == 1, "Neither the author nor the text remains")
    }

    @Test("The list of quotes drops a deleted post")
    func quotesList() async throws {
        let quotes = try await [
            HackersPub.PostFields(data: PostJSON.object(PostJSON.post(id: "q1"))),
            HackersPub.PostFields(data: PostJSON.object(PostJSON.post(id: "q2")))
        ]
        let host = try PostViewHost(
            QuotesListSheet(onPostSelected: { _ in }) { _ in
                .success(EngagementListPage(items: quotes, hasMore: false, endCursor: nil))
            }
            .frame(height: 700),
            width: 361
        )
        defer { host.close() }
        func rows() -> Int {
            host.buttons.count { $0.accessibilityLabel == PostL10n.openAction }
        }
        try await host.settle { rows() == 2 }
        PostContentEventCenter.publish(.postDeleted(postID: "q1"))
        try await host.settle { rows() == 1 }
    }

    @Test("A quoted article of 26 KB takes no more room than a short preview")
    func quotedArticle() async throws {
        let paragraph = "<p>" + String(repeating: "Lorem ipsum dolor sit amet ", count: 20) + "</p>"
        let content = String(repeating: paragraph, count: 26_000 / paragraph.utf8.count + 1)
        #expect(content.utf8.count >= 26_000)
        var height: CGFloat = 0
        let host = try PostViewHost(
            QuotedPostCard(quotedPost: quote(content: content), contentRenderMode: .lightweightText)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 },
            width: 343
        )
        defer { host.close() }
        try await host.settle { host.elements.contains { $0.accessibilityLabel?.contains("Lorem") == true } }
        let text = try #require(spoken(host).first { $0.contains("Lorem") })
        #expect(text.count < 400)
        #expect(text.hasSuffix(String(localized: "truncate.readMore")))
        #expect(height > 100 && height < 700)
    }

    @Test("The picker names what each emoji does", arguments: textSizes)
    func reactionPicker(textSize: UIContentSizeCategory) async throws {
        let group = ReactionGroupSnapshot(
            id: "heart", emoji: "❤️", customEmojiName: nil, customEmojiImageUrl: nil, totalCount: 3, viewerHasReacted: true
        )
        let custom = ReactionGroupSnapshot(
            id: "custom:parrot", emoji: nil, customEmojiName: "party_parrot", customEmojiImageUrl: nil, totalCount: 2,
            viewerHasReacted: true
        )
        var toggled: [ReactionIdentity] = []
        let host = try PostViewHost(
            ReactionPickerGrid(groups: [group, custom], isDisabled: false) { toggled.append($0) },
            width: 320,
            textSize: textSize
        )
        defer { host.close() }
        try await host.settle { host.buttons.count == supportedReactionEmojis.count + 1 }
        #expect(host.buttons.allSatisfy {
            $0.accessibilityFrame.width >= Self.minimumTarget && $0.accessibilityFrame.height >= Self.minimumTarget
        })
        let heart = try #require(host.buttons.first)
        #expect(heart.accessibilityLabel == String(format: ReactionL10n.removeFormat, "❤️"))
        #expect(heart.accessibilityValue == "3")
        #expect(heart.accessibilityTraits.contains(.selected))
        let eyes = try #require(host.element(label: String(format: ReactionL10n.addFormat, "👀")))
        #expect(!eyes.accessibilityTraits.contains(.selected))
        let parrot = try #require(host.buttons.last)
        #expect(parrot.accessibilityLabel == String(format: ReactionL10n.removeFormat, "party_parrot"))
        #expect(parrot.accessibilityActivate())
        #expect(toggled == [.custom(id: "parrot", shortcode: "party_parrot", imageURL: nil)])
    }

    @Test("Small buttons of the sheets have large targets", arguments: textSizes)
    func sheetButtons(textSize: UIContentSizeCategory) async throws {
        let host = try PostViewHost(
            VStack {
                ReactionSheetHeader {}
                ReactionErrorFeedback(message: "Failed", retryTitle: "Retry") {}
                PostLoadFailure(message: "Failed") {}
            },
            width: 320,
            textSize: textSize
        )
        defer { host.close() }
        try await host.settle { host.buttons.count == 3 }
        #expect(host.element(label: ReactionL10n.close) != nil)
        #expect(host.buttons.allSatisfy {
            $0.accessibilityFrame.width >= Self.minimumTarget && $0.accessibilityFrame.height >= Self.minimumTarget
        })
    }
}

struct NoRelationshipService: ActorRelationshipServicing {
    func perform(_: RelationshipAction, actorID _: String) async throws -> ActorRelationshipSnapshot {
        throw ServiceResponseError.unexpectedResponse
    }
}

extension ActorRelationshipSnapshot {
    static func blocked(actorID: String) -> ActorRelationshipSnapshot {
        ActorRelationshipSnapshot(actorID: actorID, followState: .none, followsViewer: false, viewerBlocks: true)
    }
}
