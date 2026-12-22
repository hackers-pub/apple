import SwiftUI

typealias NotificationEdge = HackersPub.NotificationsQuery.Data.Viewer.Notifications.Edge

enum NotificationsPresentation {
    case primary
    case companion(close: () -> Void, openPrimary: () -> Void)

    var isPrimary: Bool {
        if case .primary = self { true } else { false }
    }
}

struct NotificationsView: View {
    let controller: NotificationFeedController
    let presentation: NotificationsPresentation
    /// Whether the tab or the companion column shows the notification list. The
    /// list neither loads nor marks anything as read before that.
    let isOnScreen: Bool

    @State private var showingSettings = false
    @State private var scrollPositionID: String?
    @State private var visibleRows = VisibleNotificationRows()
    @Environment(AuthManager.self) private var authManager
    @Environment(NavigationCoordinator.self) private var navigationCoordinator
    @Environment(NotificationReadState.self) private var notificationReadState
    @Environment(\.scenePhase) private var scenePhase

    private var session: NotificationReadSession? {
        currentNotificationReadSession(for: authManager)
    }

    private var isActive: Bool {
        NotificationListPresence.isActive(
            isOnScreen: isOnScreen,
            isPrimary: presentation.isPrimary,
            currentTab: navigationCoordinator.currentTab,
            isAppActive: scenePhase == .active
        )
    }

    var body: some View {
        switch presentation {
        case .primary:
            primaryView
        case let .companion(close, openPrimary):
            companionView(close: close, openPrimary: openPrimary)
        }
    }

    private var primaryView: some View {
        NavigationStack(path: navigationCoordinator.pathBinding(for: .notifications)) {
            managedFeed
                .navigationTitle(NSLocalizedString("nav.notifications", comment: "Notifications navigation title"))
                .onChange(of: navigationCoordinator.currentTab) { _, newValue in
                    // The first load may have begun just now, because the tab appeared.
                    guard newValue == .notifications,
                          let session, controller.loadedSession == session,
                          controller.loader.phase != .loading(.first)
                    else { return }
                    refresh()
                }
                .toolbar {
                    ToolbarItem(placement: .navigation) {
                        ViewerProfileButton()
                    }

                    ToolbarItem(placement: .navigation) {
                        Button {
                            showingSettings = true
                        } label: {
                            Label(
                                NSLocalizedString("common.settings", comment: "Settings button"),
                                systemImage: "gear"
                            )
                        }
                    }
                }
                .sheet(isPresented: $showingSettings) {
                    SettingsView()
                }
                .appNavigationDestinations()
        }
    }

    private func companionView(
        close: @escaping () -> Void,
        openPrimary: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(NSLocalizedString("nav.notifications", comment: "Notifications companion title"))
                    .font(.headline)

                Spacer()

                Button(action: openPrimary) {
                    Label(
                        NSLocalizedString(
                            "notifications.openPrimary",
                            comment: "Open the full notifications tab"
                        ),
                        systemImage: "arrow.up.left.and.arrow.down.right"
                    )
                    .labelStyle(.iconOnly)
                }

                Button(action: close) {
                    Label(
                        NSLocalizedString("common.close", comment: "Close button"),
                        systemImage: "xmark"
                    )
                    .labelStyle(.iconOnly)
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal)
            .frame(minHeight: 52)

            Divider()
            managedFeed
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var managedFeed: some View {
        feed
            .safeAreaInset(edge: .top, spacing: 0) {
                PushNotificationExplanationCard()
            }
            .task(id: ListTrigger(session: session, isActive: isActive)) {
                await controller.listDidChange(
                    session: session,
                    isActive: isActive,
                    readState: notificationReadState
                )
            }
            .onChange(of: session) {
                scrollPositionID = nil
            }
            // A row can already be on screen when the list becomes active, and a
            // refresh can make a visible row the newest one.
            .onChange(of: isActive) {
                markVisibleAsRead()
            }
            .onChange(of: controller.notifications.first?.node.uuid) {
                markVisibleAsRead()
            }
    }

    @ViewBuilder
    private var feed: some View {
        if !controller.notifications.isEmpty {
            NotificationFeedContent(
                controller: controller,
                readState: notificationReadState,
                refresh: refresh,
                rowAppeared: { rowID in
                    visibleRows.ids.insert(rowID)
                    if rowID == controller.notifications.first?.node.id {
                        markVisibleAsRead()
                    }
                },
                rowDisappeared: { visibleRows.ids.remove($0) },
                retryMarkingAsRead: markVisibleAsRead,
                navigate: navigate,
                scrollPositionID: $scrollPositionID
            )
            .refreshable {
                await controller.refresh()
            }
        } else if case let .failed(.first, error) = controller.loader.phase {
            LoadFailureView(message: error.localizedDescription, retry: refresh)
        } else if controller.loader.phase == .exhausted {
            RefreshableEmptyState(
                title: NSLocalizedString("notifications.empty.title", comment: "No notifications title"),
                systemImage: "bell.slash",
                description: NSLocalizedString(
                    "notifications.empty.description",
                    comment: "No notifications description"
                )
            ) {
                await controller.refresh()
            }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func refresh() {
        Task {
            await controller.refresh()
        }
    }

    private func markVisibleAsRead() {
        Task {
            await controller.markNewestAsRead(
                visibleRowIDs: visibleRows.ids,
                isActive: isActive,
                session: session,
                readState: notificationReadState
            )
        }
    }

    private func navigate(_ action: NotificationNavigationAction) {
        switch action {
        case let .profile(handle):
            navigationCoordinator.navigateToProfile(handle: handle)
        case let .post(id):
            navigationCoordinator.navigateToPost(id: id)
        }
    }
}

private struct ListTrigger: Equatable {
    let session: NotificationReadSession?
    let isActive: Bool
}

/// The rows on screen. Not observed, because it changes with every scrolled row.
@MainActor
private final class VisibleNotificationRows {
    var ids: Set<String> = []
}
