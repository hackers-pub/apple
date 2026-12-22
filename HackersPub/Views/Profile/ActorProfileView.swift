import Kingfisher
import SwiftUI

private struct ActorRelationshipTagsView: View {
    let isRequested: Bool
    let followsViewer: Bool
    let viewerBlocks: Bool

    var body: some View {
        HStack(spacing: 8) {
            if isRequested {
                Text(NSLocalizedString("profile.tag.requested", comment: "Follow request awaits approval"))
                    .font(.caption2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.secondary.opacity(0.15))
                    .foregroundStyle(.secondary)
                    .clipShape(Capsule())
            }

            if followsViewer {
                Text(NSLocalizedString("profile.tag.followsViewer", comment: "Follows viewer tag"))
                    .font(.caption2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.blue.opacity(0.15))
                    .foregroundStyle(.blue)
                    .clipShape(Capsule())
            }

            if viewerBlocks {
                Text(NSLocalizedString("profile.tag.viewerBlocks", comment: "Viewer blocks actor tag"))
                    .font(.caption2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.red.opacity(0.15))
                    .foregroundStyle(.red)
                    .clipShape(Capsule())
            }
        }
    }
}

private struct ActorProfileActionMenu: View {
    let relationship: ActorRelationshipSnapshot
    let isPerformingAction: Bool
    let onAction: (RelationshipAction) -> Void
    let reportActionTitle: String
    let onReport: () -> Void

    var body: some View {
        Menu {
            if relationship.followsViewer {
                Button {
                    onAction(.removeFollower)
                } label: {
                    Label(NSLocalizedString("profile.action.removeFollower", comment: "Remove follower"), systemImage: "person.crop.circle.badge.minus")
                }
                .disabled(isPerformingAction)
            }

            Button(role: relationship.viewerBlocks ? nil : .destructive) {
                onAction(relationship.viewerBlocks ? .unblock : .block)
            } label: {
                Label(
                    relationship.viewerBlocks
                        ? NSLocalizedString("profile.action.unblock", comment: "Unblock actor")
                        : NSLocalizedString("profile.action.block", comment: "Block actor"),
                    systemImage: relationship.viewerBlocks ? "nosign" : "hand.raised"
                )
            }
            .disabled(isPerformingAction)

            Button {
                onReport()
            } label: {
                Label(reportActionTitle, systemImage: "flag")
            }
            .accessibilityIdentifier("profile.action.report")
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityIdentifier("profile.actions")
    }
}

private struct EditableProfileAccount: Identifiable {
    let account: HackersPub.ViewerQuery.Data.Viewer

    var id: String {
        account.id
    }
}

enum ActorProfileTab: String, CaseIterable, Identifiable {
    case posts
    case notes
    case articles

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .posts:
            return NSLocalizedString("profile.tab.posts", comment: "Profile posts tab")
        case .notes:
            return NSLocalizedString("profile.tab.notes", comment: "Profile notes tab")
        case .articles:
            return NSLocalizedString("profile.tab.articles", comment: "Profile articles tab")
        }
    }

    var emptyTitle: String {
        switch self {
        case .posts:
            return NSLocalizedString("profile.empty.posts", comment: "Empty profile posts message")
        case .notes:
            return NSLocalizedString("profile.empty.notes", comment: "Empty profile notes message")
        case .articles:
            return NSLocalizedString("profile.empty.articles", comment: "Empty profile articles message")
        }
    }
}

private struct ActorProfileRelationshipButton: View {
    let action: RelationshipAction
    let isPerformingAction: Bool
    let perform: (RelationshipAction) -> Void

    var body: some View {
        Button {
            perform(action)
        } label: {
            if isPerformingAction {
                ProgressView()
            } else {
                Text(title)
            }
        }
        .buttonStyle(.borderedProminent)
        .tint(action == .unfollow ? .red : nil)
        .frame(width: 200)
        .disabled(isPerformingAction)
    }

    private var title: String {
        switch action {
        case .unfollow:
            NSLocalizedString("profile.action.unfollow", comment: "Unfollow actor")
        case .cancelRequest:
            NSLocalizedString("profile.action.cancelRequest", comment: "Cancel a pending follow request")
        case .follow, .block, .unblock, .removeFollower:
            NSLocalizedString("profile.action.follow", comment: "Follow actor")
        }
    }
}

/// The posts of one tab, as items of the profile's scroll view.
private struct ActorProfilePostList: View {
    let model: ActorProfileModel
    let tab: ActorProfileTab

    private var loader: PagedLoader<String> {
        model.rows(for: tab).loader
    }

    var body: some View {
        LazyVStack(spacing: 0) {
            let posts = model.visiblePosts(for: tab)
            if posts.isEmpty, loader.phase == .exhausted {
                ContentUnavailableView(tab.emptyTitle, systemImage: "doc.text")
                    .padding()
            } else if posts.isEmpty, case let .failed(.first, error) = loader.phase {
                LoadFailureView(message: error.localizedDescription, retry: loader.retry)
                    .padding()
            } else {
                if posts.isEmpty, loader.phase == .idle || loader.phase == .loading(.first) {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding()
                } else if let error = loader.refreshError {
                    RefreshErrorBanner(error: error) {
                        Task {
                            await model.refresh(tab)
                        }
                    }
                }
                PostRowsView(posts: posts, loader: loader)
            }
        }
        .task {
            await model.rows(for: tab).loadIfNeeded()
        }
    }
}

struct ActorProfileView: View {
    @State private var model: ActorProfileModel
    @State private var selectedTab: ActorProfileTab = .posts
    @State private var editableProfileAccount: EditableProfileAccount?
    @State private var reportTarget: ReportContentTarget?
    @Environment(AuthManager.self) private var authManager

    /// Give the view the actor's ID as its identity: the model belongs to one actor.
    init(actor: ProfileActor) {
        _model = State(initialValue: ActorProfileModel(actor: actor))
    }

    private var actor: ProfileActor {
        model.actor
    }

    private var canShowRelationshipControls: Bool {
        authManager.isAuthenticated && !actor.isViewer
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                    .padding()

                Divider()

                Picker(NSLocalizedString("profile.tab.selector", comment: "Profile tab selector"), selection: $selectedTab) {
                    ForEach(ActorProfileTab.allCases) { tab in
                        Text(tab.title).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 12)

                ActorProfilePostList(model: model, tab: selectedTab)
                    .id(selectedTab)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .postContentDidChange)) { notification in
            model.visibility.handlePostContentNotification(notification)
        }
        .toolbar {
            if canShowRelationshipControls {
                ToolbarItem(placement: .topBarTrailing) {
                    ActorProfileActionMenu(
                        relationship: model.relationship.snapshot,
                        isPerformingAction: model.relationship.isPerformingAction,
                        onAction: perform,
                        reportActionTitle: ReportL10n.reportActorAction,
                        onReport: {
                            reportTarget = ReportContentTarget(id: actor.id, kind: .actor, handle: actor.handle)
                        }
                    )
                }
            }
        }
        .alert(
            NSLocalizedString("actorRelation.error.title", comment: "Actor relation action error title"),
            isPresented: Binding(
                get: { model.relationshipFailure != nil },
                set: { isPresented in
                    if !isPresented {
                        model.relationshipFailure = nil
                    }
                }
            ),
            presenting: model.relationshipFailure
        ) { failure in
            if failure.error.isRetryable {
                Button(NSLocalizedString("common.retry", comment: "Retry button")) {
                    perform(failure.action)
                }
            }
            Button(NSLocalizedString("compose.error.ok", comment: "OK button"), role: .cancel) {}
        } message: { failure in
            Text(failure.error.localizedDescription)
        }
        .sheet(item: $editableProfileAccount) { item in
            NavigationStack {
                EditProfileView(account: item.account) {
                    Task {
                        await model.refresh(selectedTab)
                    }
                }
            }
        }
        .sheet(item: $reportTarget) { target in
            ReportContentSheet(target: target)
        }
        .refreshable {
            await model.refresh(selectedTab)
        }
        .toolbar(.hidden, for: .tabBar)
    }

    private var header: some View {
        VStack(spacing: 16) {
            KFImage(URL(string: actor.avatarUrl))
                .placeholder {
                    Color.gray.opacity(0.2)
                }
                .resizable()
                .scaledToFill()
                .frame(width: 100, height: 100)
                .clipShape(Circle())

            VStack(spacing: 8) {
                let name = ActorNameFormatter.plain(name: actor.name, rawName: actor.rawName, handle: actor.handle)
                if name != actor.handle {
                    Text(name)
                        .font(.title)
                        .multilineTextAlignment(.center)
                }

                HStack(spacing: 8) {
                    Text(actor.handle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    if canShowRelationshipControls {
                        ActorRelationshipTagsView(
                            isRequested: model.relationship.snapshot.followState == .pending,
                            followsViewer: model.relationship.snapshot.followsViewer,
                            viewerBlocks: model.relationship.snapshot.viewerBlocks
                        )
                    }
                }
            }

            if actor.isViewer {
                Button {
                    presentProfileEditor()
                } label: {
                    Label(NSLocalizedString("profile.edit.title", comment: "Edit profile button"), systemImage: "pencil")
                }
                .buttonStyle(.borderedProminent)
            } else if canShowRelationshipControls, !model.relationship.snapshot.viewerBlocks {
                ActorProfileRelationshipButton(
                    action: model.relationship.snapshot.primaryAction,
                    isPerformingAction: model.relationship.isPerformingAction,
                    perform: perform
                )
            }

            if let bio = actor.bio {
                ProfileBioContentView(html: bio)
                    .padding(.horizontal)
            }
        }
    }

    private func perform(_ action: RelationshipAction) {
        Task {
            await model.perform(action)
        }
    }

    private func presentProfileEditor() {
        Task {
            if authManager.currentAccount == nil {
                await authManager.fetchViewer()
            }
            guard let account = authManager.currentAccount else { return }
            editableProfileAccount = EditableProfileAccount(account: account)
        }
    }
}
