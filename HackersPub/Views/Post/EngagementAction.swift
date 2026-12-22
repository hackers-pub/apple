/// What the bar needs to know about a post and its viewer.
struct EngagementState: Equatable {
    var isAuthenticated: Bool
    /// The server's word on what the viewer may do with the original of a boost,
    /// or with the post itself.
    var canReply: Bool
    var canShare: Bool
    var canQuote: Bool
    var hasShared = false
    var hasReacted = false
    var hasBookmarked = false
    var replies = 0
    var shares = 0
    var reactions = 0
    var quotes = 0
    var swapsShareGestures = false
    var swapsQuoteGestures = false

    var mayReply: Bool {
        isAuthenticated && canReply
    }

    /// Someone who already shared the post can always take that back.
    var mayShare: Bool {
        isAuthenticated && (canShare || hasShared)
    }

    var mayQuote: Bool {
        isAuthenticated && canQuote
    }
}

/// One of the bar's actions as the viewer sees and hears it.
struct EngagementAction: Identifiable, Equatable {
    /// In the order of the bar. The last ones move to the More menu first.
    enum Kind: String {
        case reply, share, react, quote, bookmark
    }

    struct Item: Equatable {
        let title: String
        let systemImage: String
    }

    let kind: Kind
    /// What a tap does.
    let primary: Item
    /// What a long press does.
    var alternate: Item?
    /// `nil` for an action that is not counted.
    var count: Int?
    var isActive = false
    /// Why the button only shows a list although the viewer is signed in.
    var restriction: String?

    var id: Kind {
        kind
    }

    /// Guests, and members whom the server does not let reply, share or quote,
    /// can still see who did.
    static func all(in state: EngagementState) -> [EngagementAction] {
        [reply(in: state), share(in: state), react(in: state), quote(in: state)]
            + (state.isAuthenticated ? [bookmark(in: state)] : [])
    }

    private static func reply(in state: EngagementState) -> EngagementAction {
        EngagementAction(
            kind: .reply,
            primary: Item(
                title: state.mayReply ? PostL10n.replyAction : PostL10n.viewRepliesAction,
                systemImage: "arrowshape.turn.up.left"
            ),
            count: state.replies,
            restriction: state.isAuthenticated && !state.mayReply ? PostL10n.replyUnavailable : nil
        )
    }

    private static func share(in state: EngagementState) -> EngagementAction {
        let image = state.hasShared ? "repeat.circle.fill" : "arrow.2.squarepath"
        let share = Item(
            title: state.hasShared ? PostL10n.undoRepostAction : PostL10n.repostAction,
            systemImage: image
        )
        let list = Item(title: PostL10n.viewSharesAction, systemImage: image)
        let tapsToShare = state.mayShare && !state.swapsShareGestures
        return EngagementAction(
            kind: .share,
            primary: tapsToShare ? share : list,
            alternate: state.mayShare ? (tapsToShare ? list : share) : nil,
            count: state.shares,
            isActive: state.hasShared,
            restriction: state.isAuthenticated && !state.mayShare ? PostL10n.repostUnavailable : nil
        )
    }

    private static func react(in state: EngagementState) -> EngagementAction {
        EngagementAction(
            kind: .react,
            primary: Item(
                title: state.isAuthenticated ? ReactionL10n.react : ReactionL10n.title,
                systemImage: state.hasReacted ? "heart.fill" : "heart"
            ),
            count: state.reactions,
            isActive: state.hasReacted
        )
    }

    private static func quote(in state: EngagementState) -> EngagementAction {
        let quote = Item(title: PostL10n.quoteAction, systemImage: "quote.bubble")
        let list = Item(title: PostL10n.viewQuotesAction, systemImage: "quote.bubble")
        let tapsToQuote = state.mayQuote && !state.swapsQuoteGestures
        return EngagementAction(
            kind: .quote,
            primary: tapsToQuote ? quote : list,
            alternate: state.mayQuote ? (tapsToQuote ? list : quote) : nil,
            count: state.quotes,
            restriction: state.isAuthenticated && !state.mayQuote ? PostL10n.quoteUnavailable : nil
        )
    }

    private static func bookmark(in state: EngagementState) -> EngagementAction {
        EngagementAction(
            kind: .bookmark,
            primary: Item(
                title: state.hasBookmarked ? PostL10n.removeBookmark : PostL10n.addBookmark,
                systemImage: state.hasBookmarked ? "bookmark.fill" : "bookmark"
            ),
            isActive: state.hasBookmarked
        )
    }
}
