import SwiftUI

/// The row of actions under a post, with everything the actions present.
///
/// State comes from `PostInteractionStore`, so every screen that shows the post
/// agrees. For a boost, all actions apply to the original.
struct PostEngagementBar<P: PostProtocol & ReactionCapablePostProtocol>: View
    where P.SharedPostType: ReactionCapablePostProtocol {
    let post: P
    let showsZeroCounts: Bool
    var allowsDeletion = true
    let onViewReplies: () -> Void
    var onQuoteComposerDismissed: () -> Void = {}
    var actions: PostActionCoordinator = .shared

    @Environment(AuthManager.self) private var authManager
    @Environment(NavigationCoordinator.self) private var navigationCoordinator
    @Environment(\.postInteractionStore) private var store
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage("engagement.sharePressActionsSwapped") private var sharePressActionsSwapped = false
    @AppStorage("engagement.quotePressActionsSwapped") private var quotePressActionsSwapped = false
    @AppStorage("engagement.confirmBeforeShare") private var confirmBeforeShare = false
    @AppStorage("engagement.confirmBeforeDelete") private var confirmBeforeDelete = true

    @State private var activeSheet: PostEngagementSheet?
    /// Outlives `activeSheet`, which is already `nil` when the sheet is gone.
    @State private var lastSheet: PostEngagementSheet?
    @State private var postIDToOpen: String?
    @State private var isShowingReactions = false
    @State private var isConfirmingShare = false
    @State private var isConfirmingDeletion = false
    @State private var isExplainingReply = false
    @State private var failure: PostActionFailure?
    @State private var isShowingFailure = false
    @State private var isSharing = false
    @State private var isBookmarking = false
    @State private var isReacting = false
    @State private var isDeleting = false

    var body: some View {
        let entry = entry
        let targets = targets
        let state = state(of: entry)
        let kind = PostKind(post)

        EngagementBarLayout(
            actions: EngagementAction.all(in: state),
            menu: PostMenuContent(
                shareURL: post.resolvedShareURL,
                report: targets.report,
                deleteTitle: allowsDeletion && targets.deletablePostID != nil ? kind.deleteAction : nil
            ),
            showsZeroCounts: showsZeroCounts,
            loading: loadingActions,
            isDeleting: isDeleting,
            perform: perform,
            run: run
        )
        .sheet(item: $activeSheet, onDismiss: sheetDidDismiss, content: sheetContent)
        .popover(isPresented: $isShowingReactions, arrowEdge: .bottom) {
            // In compact width the system shows this popover as a sheet.
            ReactionSheet(
                entry: entry,
                isSubmitting: $isReacting,
                actions: actions,
                onReactorSelected: openReactor
            )
            .frame(width: horizontalSizeClass == .regular ? 360 : nil)
            .presentationDetents([.medium, .large])
        }
        .alert(failure?.title ?? "", isPresented: $isShowingFailure, presenting: failure) { failure in
            if failure.canRetry {
                Button(PostL10n.retry) { retry(failure.action) }
                Button(PostL10n.cancel, role: .cancel) {}
            } else {
                Button(PostL10n.ok, role: .cancel) {}
            }
        } message: { failure in
            Text(failure.error.localizedDescription)
        }
        .alert(PostL10n.replyUnavailable, isPresented: $isExplainingReply) {
            Button(PostL10n.viewRepliesAction, action: onViewReplies)
            Button(PostL10n.ok, role: .cancel) {}
        }
        .modifier(
            PostActionConfirmations(
                kind: kind,
                hasShared: entry.viewerHasShared,
                isConfirmingShare: $isConfirmingShare,
                isConfirmingDeletion: $isConfirmingDeletion,
                share: { share(.confirmed) },
                delete: deletePost
            )
        )
    }

    private func sheetContent(_ sheet: PostEngagementSheet) -> some View {
        PostEngagementSheetContent(sheet: sheet, postID: post.interactionID, onPostSelected: openQuote)
    }

    private var entry: PostInteractionEntry {
        store.entry(showing: post)
    }

    private var targets: PostActionTargets {
        PostActionTargets(
            post: post,
            isAuthenticated: isAuthenticated,
            viewerHandle: authManager.accountIdentity?.handle
        )
    }

    private var isAuthenticated: Bool {
        authManager.isAuthenticated
    }

    private func state(of entry: PostInteractionEntry) -> EngagementState {
        EngagementState(
            isAuthenticated: isAuthenticated,
            canReply: post.sharedPost?.viewerCanReply ?? post.viewerCanReply,
            canShare: post.sharedPost?.viewerCanShare ?? post.viewerCanShare,
            canQuote: post.sharedPost?.viewerCanQuote ?? post.viewerCanQuote,
            hasShared: entry.viewerHasShared,
            hasReacted: entry.reactionGroups?.contains(where: \.viewerHasReacted) == true,
            hasBookmarked: entry.viewerHasBookmarked,
            replies: entry.replies,
            shares: entry.shares,
            reactions: entry.reactions,
            quotes: entry.quotes,
            swapsShareGestures: sharePressActionsSwapped,
            swapsQuoteGestures: quotePressActionsSwapped
        )
    }

    private var loadingActions: Set<EngagementAction.Kind> {
        var actions: Set<EngagementAction.Kind> = []
        if isSharing { actions.insert(.share) }
        if isReacting { actions.insert(.react) }
        if isBookmarking { actions.insert(.bookmark) }
        return actions
    }

    // MARK: Presentation

    private func present(_ sheet: PostEngagementSheet) {
        lastSheet = sheet
        activeSheet = sheet
    }

    private func sheetDidDismiss() {
        if let postID = postIDToOpen {
            postIDToOpen = nil
            navigationCoordinator.navigateToPost(id: postID)
        } else if lastSheet == .quote {
            onQuoteComposerDismissed()
        }
    }

    /// Navigates once the sheet is gone.
    private func openQuote(id: String) {
        postIDToOpen = id
        activeSheet = nil
    }

    private func openReactor(handle: String) {
        isShowingReactions = false
        navigationCoordinator.navigateToProfile(handle: handle)
    }

    private func report(_ result: Result<Void, UserFacingError>, of action: PostActionFailure.Action) {
        guard case let .failure(error) = result else { return }
        failure = PostActionFailure(action: action, error: error)
        isShowingFailure = true
    }

    // MARK: Actions

    // `Task.immediate` ties each action to the account that is signed in now.

    private func perform(_ action: EngagementAction.Kind, _ gesture: EngagementGesture) {
        let trigger: PostEngagementTrigger = gesture == .tap ? .tap : .longPress
        switch action {
        case .reply: reply()
        case .share: share(trigger)
        case .react: isShowingReactions = true
        case .quote: quote(trigger)
        case .bookmark: toggleBookmark()
        }
    }

    private func run(_ command: PostMoreMenu.Command) {
        switch command {
        case .delete: requestDeletion()
        case let .report(target): present(.report(target))
        }
    }

    private func reply() {
        if state(of: entry).mayReply {
            present(.reply)
        } else if isAuthenticated {
            isExplainingReply = true
        } else {
            onViewReplies()
        }
    }

    private func restriction(of kind: EngagementAction.Kind) -> String? {
        EngagementAction.all(in: state(of: entry)).first { $0.kind == kind }?.restriction
    }

    private func share(_ trigger: PostEngagementTrigger) {
        switch PostEngagementAccessPolicy.share(
            trigger,
            isAllowed: state(of: entry).mayShare,
            actionsSwapped: sharePressActionsSwapped,
            confirmsFirst: confirmBeforeShare
        ) {
        case .viewShares:
            present(.shares(restriction: restriction(of: .share)))
        case .confirm:
            isConfirmingShare = !isSharing
        case .toggle:
            toggleShare()
        }
    }

    private func quote(_ trigger: PostEngagementTrigger) {
        switch PostEngagementAccessPolicy.quote(
            trigger,
            isAllowed: state(of: entry).mayQuote,
            actionsSwapped: quotePressActionsSwapped
        ) {
        case .compose:
            present(.quote)
        case .viewQuotes:
            present(.quotes(restriction: restriction(of: .quote)))
        }
    }

    private func retry(_ action: PostActionFailure.Action) {
        switch action {
        case .share: share(.confirmed)
        case .bookmark: toggleBookmark()
        case .delete: requestDeletion()
        }
    }

    private func toggleShare() {
        guard !isSharing else { return }
        isSharing = true
        Task.immediate {
            let result = await actions.toggleShare(postID: post.interactionID)
            isSharing = false
            report(result, of: .share)
        }
    }

    private func toggleBookmark() {
        guard !isBookmarking else { return }
        isBookmarking = true
        Task.immediate {
            let entry = entry
            let result = await actions.toggleBookmark(postID: entry.postID)
            isBookmarking = false
            report(result, of: .bookmark)
            if case .success = result {
                PostContentEventCenter.publish(
                    .bookmarkChanged(postID: entry.postID, isBookmarked: entry.viewerHasBookmarked)
                )
            }
        }
    }

    private func requestDeletion() {
        if confirmBeforeDelete {
            isConfirmingDeletion = true
        } else {
            deletePost()
        }
    }

    private func deletePost() {
        guard !isDeleting, let postID = targets.deletablePostID else { return }
        isDeleting = true
        Task.immediate {
            let result = await actions.delete(postID: postID)
            isDeleting = false
            report(result, of: .delete)
            if case .success = result {
                PostContentEventCenter.publish(.postDeleted(postID: postID))
                NotificationCenter.default.post(name: Notification.Name("RefreshTimeline"), object: nil)
            }
        }
    }
}
