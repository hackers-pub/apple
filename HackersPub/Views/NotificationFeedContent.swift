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
    @Environment(\.feedMaximumWidth) private var feedMaximumWidth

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
                LazyVStack(spacing: 0) {
                    if controller.pendingGapInsertionIndex == 0 {
                        gapRow
                    }

                    ForEach(Array(controller.notifications.enumerated()), id: \.element.node.id) { index, notification in
                        NotificationRowView(notification: notification.node, navigate: navigate)
                            .padding()
                            .id(notification.node.id)
                            .onAppear { rowAppeared(notification.node.id) }
                            .onDisappear { rowDisappeared(notification.node.id) }

                        Divider()

                        if controller.pendingGapInsertionIndex == index + 1 {
                            gapRow
                        }
                    }

                    PagingFooter(loader: controller.loader)
                }
                .scrollTargetLayout()
                .frame(maxWidth: feedMaximumWidth ?? .infinity)
                .frame(maxWidth: .infinity)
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
                .foregroundStyle(.secondary)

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
