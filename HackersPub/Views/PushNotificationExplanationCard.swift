import SwiftUI
import UserNotifications

enum PushNotificationExplanationPolicy {
    static let dismissedKey = "push.explanation.dismissed"

    /// The explanation is shown once per install, only to signed-in viewers whose permission has
    /// never been asked. Before the real status is read it stays hidden so it cannot flash.
    static func shouldShow(
        hasLoadedStatus: Bool,
        status: UNAuthorizationStatus,
        isSignedIn: Bool,
        isDismissed: Bool
    ) -> Bool {
        hasLoadedStatus && status == .notDetermined && isSignedIn && !isDismissed
    }
}

/// Inline card on the notifications list that explains push notifications before the system
/// permission prompt. The prompt is only ever shown from its "Turn On" button.
struct PushNotificationExplanationCard: View {
    @Environment(AuthManager.self) private var authManager
    @AppStorage(PushNotificationExplanationPolicy.dismissedKey) private var isDismissed = false
    @State private var pushCoordinator = PushNotificationCoordinator.shared
    @State private var isRequesting = false

    var body: some View {
        if PushNotificationExplanationPolicy.shouldShow(
            hasLoadedStatus: pushCoordinator.hasLoadedAuthorizationStatus,
            status: pushCoordinator.authorizationStatus,
            isSignedIn: currentNotificationReadSession(for: authManager) != nil,
            isDismissed: isDismissed
        ) {
            card
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "bell.badge")
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(NSLocalizedString("push.explanation.title", comment: "Push explanation title"))
                        .font(.headline)
                    Text(NSLocalizedString("push.explanation.message", comment: "Push explanation message"))
                        .font(.subheadline)
                        .foregroundStyle(.secondaryText)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            // Large text leaves no room for both side by side.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { buttons }
                VStack(alignment: .trailing, spacing: 12) { buttons }
            }
            .disabled(isRequesting)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal)
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var buttons: some View {
        Button(NSLocalizedString("push.explanation.notNow", comment: "Dismiss push explanation")) {
            isDismissed = true
        }
        .buttonStyle(.bordered)
        Button(NSLocalizedString("push.explanation.turnOn", comment: "Enable push notifications"), action: turnOn)
            .buttonStyle(.borderedProminent)
    }

    private func turnOn() {
        guard !isRequesting else { return }
        isRequesting = true
        Task {
            _ = await pushCoordinator.requestAuthorization()
            // Report the session again in case the coordinator has not seen it yet; this is a
            // no-op when it already has, and registration follows the new permission status.
            await pushCoordinator.sessionDidChange(currentNotificationReadSession(for: authManager))
            isDismissed = true
            isRequesting = false
        }
    }
}
