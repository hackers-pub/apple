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
    @State private var failure: PostActionFailure?
    @State private var isShowingFailure = false
    @State private var isSharing = false
    @State private var isBookmarking = false
    @State private var isReacting = false
    @State private var isDeleting = false

    var body: some View {
        let entry = entry
        let targets = targets

        HStack(spacing: 16) {
            EngagementToolbarButton(
                icon: "arrowshape.turn.up.left",
                count: entry.replies,
                showsZeroCount: showsZeroCounts,
                accessibilityLabel: isAuthenticated ? PostL10n.repliesTitle : PostL10n.viewRepliesAction,
                onTap: reply
            )

            EngagementToolbarButton(
                icon: "arrow.2.squarepath",
                count: entry.shares,
                showsZeroCount: showsZeroCounts,
                accessibilityLabel: isAuthenticated ? PostL10n.sharesTitle : PostL10n.viewSharesAction,
                accessibilityLongPressLabel: shareLongPressLabel(hasShared: entry.viewerHasShared),
                tint: entry.viewerHasShared ? .green : .secondary,
                isLoading: isSharing,
                onTap: { share(.tap) },
                onLongPress: { share(.longPress) }
            )

            EngagementToolbarButton(
                icon: entry.viewerHasReacted ? "heart.fill" : "heart",
                count: entry.reactions,
                showsZeroCount: showsZeroCounts,
                accessibilityLabel: ReactionL10n.title,
                tint: entry.viewerHasReacted ? .red : .secondary,
                isLoading: isReacting,
                onTap: { isShowingReactions = true }
            )

            EngagementToolbarButton(
                icon: "quote.bubble",
                count: entry.quotes,
                showsZeroCount: showsZeroCounts,
                accessibilityLabel: PostL10n.quotesTitle,
                accessibilityLongPressLabel: quotePressActionsSwapped
                    ? PostL10n.quoteAction
                    : PostL10n.viewQuotesAction,
                onTap: { quote(.tap) },
                onLongPress: { quote(.longPress) }
            )

            Spacer()

            if isAuthenticated {
                EngagementIconButton(
                    title: entry.viewerHasBookmarked ? PostL10n.removeBookmark : PostL10n.addBookmark,
                    systemImage: entry.viewerHasBookmarked ? "bookmark.fill" : "bookmark",
                    tint: entry.viewerHasBookmarked ? .yellow : .secondary,
                    isLoading: isBookmarking,
                    action: toggleBookmark
                )
            }

            if let shareURL = post.resolvedShareURL {
                ShareLink(item: shareURL) {
                    Label(PostL10n.shareAction, systemImage: "square.and.arrow.up")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
            }

            if allowsDeletion, targets.deletablePostID != nil {
                EngagementIconButton(
                    title: PostL10n.deleteAction,
                    systemImage: "trash",
                    tint: .red,
                    isLoading: isDeleting,
                    action: requestDeletion
                )
            }

            if let report = targets.report {
                PostMoreMenu(report: report)
            }
        }
        .foregroundStyle(.secondary)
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
        .modifier(
            PostActionConfirmations(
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
        store.entry(forID: post.interactionID) ?? store.entry(for: PostInteractionSeed(post: post))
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

    private func shareLongPressLabel(hasShared: Bool) -> String {
        guard isAuthenticated, sharePressActionsSwapped else { return PostL10n.viewSharesAction }
        return hasShared ? PostL10n.unshareAction : PostL10n.shareAction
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

    private func reply() {
        if isAuthenticated {
            present(.reply)
        } else {
            onViewReplies()
        }
    }

    private func share(_ trigger: PostEngagementTrigger) {
        switch PostEngagementAccessPolicy.share(
            trigger,
            isAuthenticated: isAuthenticated,
            actionsSwapped: sharePressActionsSwapped,
            confirmsFirst: confirmBeforeShare
        ) {
        case .viewShares:
            present(.shares)
        case .confirm:
            isConfirmingShare = !isSharing
        case .toggle:
            toggleShare()
        }
    }

    private func quote(_ trigger: PostEngagementTrigger) {
        switch PostEngagementAccessPolicy.quote(
            trigger,
            isAuthenticated: isAuthenticated,
            actionsSwapped: quotePressActionsSwapped
        ) {
        case .compose:
            present(.quote)
        case .viewQuotes:
            present(.quotes)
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

private extension PostInteractionEntry {
    var viewerHasReacted: Bool {
        reactionGroups?.contains(where: \.viewerHasReacted) == true
    }
}
