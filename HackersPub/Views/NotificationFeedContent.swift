import SwiftUI

struct NotificationFeedContent: View {
    let controller: NotificationFeedController
    let readState: NotificationReadState
    let refresh: () -> Void
    let rowAppeared: (String) -> Void
    let rowDisappeared: (String) -> Void
    let retryMarkingAsRead: () -> Void
    let navigate: (NotificationNavigationAction) -> Void
    @Binding var scrollPositionID: String?

    var body: some View {
        VStack(spacing: 0) {
            if let message = readState.presentation.readErrorMessage {
                NotificationReadSyncFailureBanner(
                    message: message,
                    isRetrying: readState.presentation.isMarking,
                    onRetry: retryMarkingAsRead
                )
                Divider()
            }

            if let error = controller.loader.refreshError {
                RefreshErrorBanner(error: error, retry: refresh)
                Divider()
            }

            ScrollView {
                // With large text the card is taller than the screen, so it has to scroll.
                PushNotificationExplanationCard()
                    .readableFeedWidth()
                LazyVStack(spacing: 0) {
                    if controller.pendingGapInsertionIndex == 0 {
                        gapRow
                    }

                    ForEach(controller.notifications.enumerated(), id: \.element.node.id) { index, edge in
                        // One view per row. A hidden notification stays in the list
                        // without a height, so that it still counts as read.
                        VStack(spacing: 0) {
                            if !controller.isHidden(edge.node) {
                                NotificationRowView(
                                    notification: edge.node,
                                    invitations: controller.invitations,
                                    navigate: navigate
                                )
                                .padding()
                                Divider()
                            }
                            if controller.pendingGapInsertionIndex == index + 1 {
                                gapRow
                            }
                        }
                        .onAppear { rowAppeared(edge.node.id) }
                        .onDisappear { rowDisappeared(edge.node.id) }
                    }

                    if controller.loader.phase == .exhausted,
                       controller.notifications.allSatisfy({ controller.isHidden($0.node) }) {
                        ContentUnavailableView(
                            NSLocalizedString("notifications.empty.title", comment: "No notifications title"),
                            systemImage: "bell.slash"
                        )
                        .padding(.vertical, 48)
                    }

                    PagingFooter(loader: controller.loader)
                }
                .scrollTargetLayout()
                .readableFeedWidth()
            }
            .scrollPosition(id: $scrollPositionID)
        }
    }

    private var gapRow: some View {
        VStack(spacing: 0) {
            NotificationGapFillRow(isLoading: controller.isGapLoading, error: controller.gapError) {
                Task {
                    await controller.loadGap()
                }
            }
            Divider()
        }
    }
}

private struct NotificationGapFillRow: View {
    let isLoading: Bool
    let error: UserFacingError?
    let action: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let error {
                Text(error.localizedDescription)
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .multilineTextAlignment(.center)
                    .padding([.horizontal, .top])
            }
            Button(action: action) {
                Group {
                    if isLoading {
                        ProgressView()
                    } else {
                        Label(
                            NSLocalizedString("notifications.loadGap", comment: "Load missing notification gap"),
                            systemImage: "arrow.down"
                        )
                    }
                }
                .frame(maxWidth: .infinity)
                .minimumHitTarget()
            }
            .buttonStyle(.plain)
            .disabled(isLoading)
            .accessibilityLabel(
                NSLocalizedString("notifications.loadGap", comment: "Load missing notification gap")
            )
        }
    }
}

struct NotificationReadSyncFailureBanner: View {
    let message: String
    let isRetrying: Bool
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(NSLocalizedString("notifications.read.error", comment: "Unable to sync notification read status"))
                .font(.footnote)
                .fontWeight(.semibold)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondaryText)

            Button(action: onRetry) {
                HStack(spacing: 6) {
                    if isRetrying {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Text(NSLocalizedString("notifications.read.retry", comment: "Retry marking notifications as read"))
                }
            }
            .buttonStyle(.bordered)
            .disabled(isRetrying)
            .accessibilityLabel(
                NSLocalizedString("notifications.read.retry", comment: "Retry marking notifications as read")
            )
            .accessibilityIdentifier("notifications.read.retry")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.thinMaterial)
        .accessibilityElement(children: .contain)
    }
}
