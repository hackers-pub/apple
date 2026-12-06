import CryptoKit
import Foundation
import Observation
import os
import UserNotifications

/// Owns APNs permission, device-token registration, badge/delivered-notification cleanup, and
/// notification taps. Taps are stored as payloads and resolved against the signed-in account only
/// when dispatched, so a cold-start tap that arrives before authentication finishes is not lost.
@MainActor
@Observable
final class PushNotificationCoordinator: NSObject {
    static let shared = PushNotificationCoordinator()

    static let registrationRefreshInterval: TimeInterval = 24 * 60 * 60

    private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    /// `false` until the system permission status has been read once, so UI that depends on
    /// `.notDetermined` does not flash before the real status is known.
    private(set) var hasLoadedAuthorizationStatus = false
    /// A tapped notification awaiting dispatch. Observe it to dispatch once authentication loads.
    private(set) var pendingPayload: PushNotificationPayload?

    /// The backend registrar. The app installs the GraphQL-backed implementation at launch.
    @ObservationIgnored var registrar: any PushTargetRegistering
    /// Returns the signed-in account's Relay ID, or `nil` until the account is known.
    @ObservationIgnored var currentAccountNodeID: @MainActor () -> String? = { nil }
    /// Returns `true` while the notifications list is on screen, so foreground banners are suppressed.
    @ObservationIgnored var isNotificationsVisible: @MainActor () -> Bool = { false }
    /// Invoked for foreground notifications addressed to the signed-in account.
    @ObservationIgnored var onForegroundNotification: @MainActor () -> Void = {}

    @ObservationIgnored private let center: any PushNotificationCenterClient
    @ObservationIgnored private let remoteRegistration: any RemoteNotificationRegistrationTriggering
    @ObservationIgnored private let recordStore: any PushRegistrationRecordStoring
    @ObservationIgnored private let environment: @MainActor () -> APNsEnvironment
    @ObservationIgnored private let now: @MainActor () -> Date

    @ObservationIgnored private var session: NotificationReadSession?
    @ObservationIgnored private(set) var deviceToken: String?
    @ObservationIgnored private var inFlightRegistrations: [RegistrationKey: Task<Void, Never>] = [:]
    @ObservationIgnored private var localStateGeneration: UInt64 = 0
    @ObservationIgnored private var badgeTask: Task<Void, Never>?

    init(
        registrar: (any PushTargetRegistering)? = nil,
        center: (any PushNotificationCenterClient)? = nil,
        remoteRegistration: (any RemoteNotificationRegistrationTriggering)? = nil,
        recordStore: (any PushRegistrationRecordStoring)? = nil,
        environment: (@MainActor () -> APNsEnvironment)? = nil,
        now: (@MainActor () -> Date)? = nil
    ) {
        self.registrar = registrar ?? NoopPushTargetRegistrar()
        self.center = center ?? LivePushNotificationCenterClient()
        self.remoteRegistration = remoteRegistration ?? LiveRemoteNotificationTrigger()
        self.recordStore = recordStore ?? UserDefaultsPushRegistrationRecordStore()
        self.environment = environment ?? { APNsEnvironment.current }
        self.now = now ?? { Date() }
        super.init()
    }

    // MARK: - Registration

    /// Call whenever the signed-in session changes, including `nil` on sign-out. Signing out does
    /// not unregister; use `unregisterCurrentDevice` before revoking and `clearLocalState` after.
    func sessionDidChange(_ session: NotificationReadSession?) async {
        guard self.session != session else { return }
        self.session = session
        guard session != nil else { return }
        await refreshAuthorizationAndRegister()
    }

    /// Call when the scene becomes active: refreshes the permission status and re-registers if due.
    func appDidBecomeActive() async {
        await refreshAuthorizationAndRegister()
    }

    /// Re-reads the permission status (for example when a settings screen appears) and registers
    /// if the signed-in session is due.
    func refreshAuthorization() async {
        await refreshAuthorizationAndRegister()
    }

    func didReceiveDeviceToken(_ hex: String) async {
        let token = hex.lowercased()
        guard !token.isEmpty else { return }
        deviceToken = token
        await registerIfNeeded()
    }

    func didFailToRegister(_ error: any Error) {
        pushNotificationLogger.error(
            "APNs registration failed: \(String(describing: error), privacy: .public)"
        )
    }

    /// Shows the system permission prompt. Call only from an explicit user action.
    func requestAuthorization() async -> Bool {
        let granted: Bool
        do {
            granted = try await center.requestAuthorization()
        } catch {
            pushNotificationLogger.error(
                "Notification authorization request failed: \(String(describing: error), privacy: .public)"
            )
            granted = false
        }
        await refreshAuthorizationAndRegister()
        return granted
    }

    /// Best-effort removal of this device's push target for the session that is about to end.
    /// Errors and timeouts are swallowed so sign-out never blocks on the network.
    func unregisterCurrentDevice(sessionToken: String, timeout: Duration) async {
        guard let token = deviceToken ?? recordStore.load()?.token else { return }
        let registrar = registrar
        let binding = Self.credentialBinding(sessionToken: sessionToken)
        let work = Task<Void, any Error> {
            try await AuthRequestCredentialBinding.$current.withValue(binding) {
                try await registrar.unregister(token: token)
            }
        }
        let completed = await Self.waitForCompletion(of: work, timeout: timeout)
        if !completed {
            work.cancel()
            pushNotificationLogger.info("APNs unregistration timed out")
        } else if case let .failure(error) = await work.result {
            pushNotificationLogger.error(
                "APNs unregistration failed: \(String(describing: error), privacy: .public)"
            )
        }
    }

    /// Removes delivered notifications, resets the app badge, and forgets the registration record
    /// and any pending tap. Safe to call repeatedly.
    func clearLocalState() async {
        localStateGeneration &+= 1
        pendingPayload = nil
        recordStore.clear()
        center.removeAllDeliveredNotifications()
        await enqueueBadgeUpdate(0).value
    }

    func updateBadge(_ count: Int) {
        enqueueBadgeUpdate(max(0, count))
    }

    /// Removes notifications from Notification Center without forgetting the registration record.
    /// Call only after the server confirmed that the notifications were marked as read.
    func clearDeliveredNotifications() {
        center.removeAllDeliveredNotifications()
    }

    private func refreshAuthorizationAndRegister() async {
        let status = await center.authorizationStatus()
        authorizationStatus = status
        hasLoadedAuthorizationStatus = true
        guard session != nil, Self.permitsRegistration(status) else { return }
        remoteRegistration.registerForRemoteNotifications()
        await registerIfNeeded()
    }

    private func registerIfNeeded() async {
        guard let session,
              let token = deviceToken,
              Self.permitsRegistration(authorizationStatus)
        else {
            return
        }
        let key = RegistrationKey(
            token: token,
            environment: environment(),
            accountID: session.accountID,
            sessionFingerprint: Self.sessionFingerprint(session.sessionToken)
        )
        if let record = recordStore.load(), !needsRegistration(record: record, key: key) {
            return
        }
        if let inFlight = inFlightRegistrations[key] {
            await inFlight.value
            return
        }
        let task = Task { await self.performRegistration(key: key, session: session) }
        inFlightRegistrations[key] = task
        await task.value
        if inFlightRegistrations[key] == task {
            inFlightRegistrations[key] = nil
        }
    }

    private func needsRegistration(record: PushRegistrationRecord, key: RegistrationKey) -> Bool {
        guard record.token == key.token,
              record.environment == key.environment,
              record.accountID == key.accountID,
              record.sessionFingerprint == key.sessionFingerprint
        else {
            return true
        }
        let age = now().timeIntervalSince(record.registeredAt)
        return age < 0 || age >= Self.registrationRefreshInterval
    }

    private func performRegistration(key: RegistrationKey, session: NotificationReadSession) async {
        let generation = localStateGeneration
        guard self.session == session else { return }
        let registrar = registrar
        let binding = Self.credentialBinding(sessionToken: session.sessionToken)
        do {
            try await AuthRequestCredentialBinding.$current.withValue(binding) {
                try await registrar.register(token: key.token, environment: key.environment)
            }
        } catch {
            pushNotificationLogger.error(
                "APNs target registration failed: \(String(describing: error), privacy: .public)"
            )
            return
        }
        guard self.session == session, localStateGeneration == generation else { return }
        recordStore.save(
            PushRegistrationRecord(
                token: key.token,
                environment: key.environment,
                accountID: key.accountID,
                sessionFingerprint: key.sessionFingerprint,
                registeredAt: now()
            )
        )
    }

    @discardableResult
    private func enqueueBadgeUpdate(_ count: Int) -> Task<Void, Never> {
        let previous = badgeTask
        let center = center
        let task = Task {
            await previous?.value
            do {
                try await center.setBadgeCount(count)
            } catch {
                pushNotificationLogger.error(
                    "Badge update failed: \(String(describing: error), privacy: .public)"
                )
            }
        }
        badgeTask = task
        return task
    }

    static func permitsRegistration(_ status: UNAuthorizationStatus) -> Bool {
        switch status {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined, .denied:
            return false
        @unknown default:
            return false
        }
    }

    static func sessionFingerprint(_ sessionToken: String) -> String {
        SHA256.hash(data: Data(sessionToken.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Requests run inside this binding are refused before sending unless the live credential is
    /// still the session they were started for.
    static func credentialBinding(sessionToken: String) -> AuthRequestCredentialBinding {
        AuthRequestCredentialBinding { liveToken in
            guard liveToken == sessionToken else {
                throw PushRegistrationError.sessionChanged
            }
        }
    }

    private static func waitForCompletion(
        of work: Task<Void, any Error>,
        timeout: Duration
    ) async -> Bool {
        let gate = CompletionGate()
        return await withCheckedContinuation { continuation in
            gate.continuation = continuation
            gate.timer = Task {
                try? await Task.sleep(for: timeout)
                gate.finish(false)
            }
            Task {
                _ = await work.result
                gate.finish(true)
            }
        }
    }
}

// MARK: - Taps

extension PushNotificationCoordinator {
    func receiveNotificationResponse(_ payload: PushNotificationPayload) {
        pendingPayload = payload
    }

    /// Resolves and clears the pending tap against the account that is signed in now.
    func consumePendingRoute(currentAccountNodeID: String?) -> PushNotificationRoute? {
        guard let payload = pendingPayload else { return nil }
        pendingPayload = nil
        return payload.route(currentAccountNodeID: currentAccountNodeID)
    }

    /// Dispatches the pending tap once authentication has loaded. Returns `true` when the tap was
    /// consumed. Signed-out viewers stay on the default tab.
    @discardableResult
    func dispatchPendingRoute(
        authLoaded: Bool,
        signedIn: Bool,
        currentAccountNodeID: String?,
        navigationCoordinator: NavigationCoordinator
    ) -> Bool {
        guard authLoaded, pendingPayload != nil else { return false }
        let route = consumePendingRoute(currentAccountNodeID: signedIn ? currentAccountNodeID : nil)
        guard signedIn, let route else { return true }
        Self.dispatch(route, navigationCoordinator: navigationCoordinator)
        return true
    }

    @discardableResult
    func dispatchPendingRoute(
        authManager: AuthManager,
        navigationCoordinator: NavigationCoordinator
    ) -> Bool {
        dispatchPendingRoute(
            authLoaded: !authManager.isLoading,
            signedIn: authManager.isAuthenticated,
            currentAccountNodeID: authManager.currentAccount?.id,
            navigationCoordinator: navigationCoordinator
        )
    }

    static func dispatch(_ route: PushNotificationRoute, navigationCoordinator: NavigationCoordinator) {
        navigationCoordinator.cancelPostRoute()
        switch route {
        case let .post(nodeID):
            navigationCoordinator.setCurrentTab(.notifications, requested: true)
            navigationCoordinator.navigateToPost(id: nodeID, on: .notifications)
        case let .profile(handle):
            navigationCoordinator.navigateToProfile(handle: handle, on: .notifications)
        case .notifications:
            navigationCoordinator.setCurrentTab(.notifications, requested: true)
        }
    }

    func foregroundPresentationOptions(for payload: PushNotificationPayload) -> UNNotificationPresentationOptions {
        guard let accountNodeID = payload.accountNodeID, accountNodeID == currentAccountNodeID() else { return [] }
        onForegroundNotification()
        return isNotificationsVisible() ? [.list] : [.banner, .list, .sound]
    }
}

extension PushNotificationCoordinator: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        let payload = PushNotificationPayload(userInfo: response.notification.request.content.userInfo)
        await receiveNotificationResponse(payload)
    }

    nonisolated func userNotificationCenter(
        _: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let payload = PushNotificationPayload(userInfo: notification.request.content.userInfo)
        return await foregroundPresentationOptions(for: payload)
    }
}

private struct RegistrationKey: Hashable {
    let token: String
    let environment: APNsEnvironment
    let accountID: String
    let sessionFingerprint: String
}

@MainActor
private final class CompletionGate {
    var continuation: CheckedContinuation<Bool, Never>?
    var timer: Task<Void, Never>?

    func finish(_ completed: Bool) {
        guard let continuation else { return }
        self.continuation = nil
        timer?.cancel()
        timer = nil
        continuation.resume(returning: completed)
    }
}

private let pushNotificationLogger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "pub.hackers.HackersPub",
    category: "push-notifications"
)
