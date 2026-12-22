import CryptoKit
import Foundation
import Observation
import os
import UIKit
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
    /// The window the tap belongs to. `nil` lets the first window that is ready take it.
    @ObservationIgnored private var pendingSceneID: String?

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
    @ObservationIgnored let recordStore: any PushRegistrationRecordStoring
    @ObservationIgnored private let environment: @MainActor () -> APNsEnvironment
    @ObservationIgnored private let now: @MainActor () -> Date

    @ObservationIgnored private var session: NotificationReadSession?
    @ObservationIgnored private(set) var deviceToken: String?
    @ObservationIgnored var inFlightRegistrations: [PushRegistrationKey: Task<Void, Never>] = [:]
    @ObservationIgnored var endingSessionFingerprints: Set<String> = []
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

    /// Removes delivered notifications, resets the app badge, and forgets the registration record
    /// and any pending tap. Safe to call repeatedly.
    func clearLocalState() async {
        localStateGeneration &+= 1
        pendingPayload = nil
        pendingSceneID = nil
        recordStore.clear()
        center.removeAllDeliveredNotifications()
        await enqueueBadgeUpdate(0).value
    }

    func updateBadge(_ count: Int) {
        enqueueBadgeUpdate(max(0, count))
    }

    /// Captures delivered notification identifiers currently in Notification Center so a later
    /// `clearDeliveredNotifications(identifiers:)` removes only notifications already present.
    func snapshotDeliveredNotificationIdentifiers() async -> [String] {
        await center.deliveredNotificationIdentifiers()
    }

    /// Removes previously captured notifications from Notification Center without forgetting the
    /// registration record. Call only after the server confirmed zero unread notifications.
    func clearDeliveredNotifications(identifiers: [String]) {
        guard !identifiers.isEmpty else { return }
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    private func refreshAuthorizationAndRegister() async {
        let status = await center.authorizationStatus()
        authorizationStatus = status
        hasLoadedAuthorizationStatus = true
        guard let session,
              !endingSessionFingerprints.contains(Self.sessionFingerprint(session.sessionToken)),
              Self.permitsRegistration(status)
        else { return }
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
        let fingerprint = Self.sessionFingerprint(session.sessionToken)
        guard !endingSessionFingerprints.contains(fingerprint) else { return }
        let key = PushRegistrationKey(
            token: token,
            environment: environment(),
            accountID: session.accountID,
            sessionFingerprint: fingerprint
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

    private func needsRegistration(record: PushRegistrationRecord, key: PushRegistrationKey) -> Bool {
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

    private func performRegistration(key: PushRegistrationKey, session: NotificationReadSession) async {
        let generation = localStateGeneration
        guard self.session == session, !endingSessionFingerprints.contains(key.sessionFingerprint) else { return }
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
        guard self.session == session,
              localStateGeneration == generation,
              !endingSessionFingerprints.contains(key.sessionFingerprint)
        else { return }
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
}

extension Notification.Name {
    /// Posted on the main actor when a push for the signed-in account arrives while a window shows the
    /// notifications list. The list should load what is new.
    static let pushArrivedWhileNotificationsVisible = Notification.Name(
        "pub.hackers.pushArrivedWhileNotificationsVisible"
    )
}

// MARK: - Taps

extension PushNotificationCoordinator {
    func receiveNotificationResponse(_ payload: PushNotificationPayload, targetSceneID: String? = nil) {
        pendingSceneID = targetSceneID
        pendingPayload = payload
    }

    /// Resolves and clears the pending tap against the account that is signed in now.
    func consumePendingRoute(currentAccountNodeID: String?) -> PushNotificationRoute? {
        guard let payload = pendingPayload else { return nil }
        pendingPayload = nil
        pendingSceneID = nil
        return payload.route(currentAccountNodeID: currentAccountNodeID)
    }

    /// Dispatches the pending tap once authentication has loaded. Returns `true` when the tap was
    /// consumed. Signed-out viewers stay on the default tab. A tap that belongs to another window is
    /// left for that window.
    @discardableResult
    func dispatchPendingRoute(
        authLoaded: Bool,
        signedIn: Bool,
        currentAccountNodeID: String?,
        sceneID: String? = nil,
        navigationCoordinator: NavigationCoordinator
    ) -> Bool {
        guard authLoaded,
              pendingPayload != nil,
              pendingSceneID == nil || pendingSceneID == sceneID
        else { return false }
        let route = consumePendingRoute(currentAccountNodeID: signedIn ? currentAccountNodeID : nil)
        guard signedIn, let route else { return true }
        Self.dispatch(route, navigationCoordinator: navigationCoordinator)
        return true
    }

    @discardableResult
    func dispatchPendingRoute(
        authManager: AuthManager,
        sceneID: String,
        navigationCoordinator: NavigationCoordinator
    ) -> Bool {
        dispatchPendingRoute(
            // The route depends on whether the push was meant for the signed-in account.
            authLoaded: !authManager.isLoading
                && (!authManager.isAuthenticated || authManager.accountIdentity != nil),
            signedIn: authManager.isAuthenticated,
            currentAccountNodeID: authManager.accountIdentity?.id,
            sceneID: sceneID,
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
        guard isNotificationsVisible() else { return [.banner, .list, .sound] }
        NotificationCenter.default.post(name: .pushArrivedWhileNotificationsVisible, object: self)
        return [.list]
    }
}

extension PushNotificationCoordinator: UNUserNotificationCenterDelegate {
    // Completion-handler methods avoid the async ObjC bridge calling UIKit's completion
    // handler off the main thread (which crashes UIApplication on notification taps).
    nonisolated func userNotificationCenter(
        _: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        handleNotificationResponse(
            actionIdentifier: response.actionIdentifier,
            userInfo: response.notification.request.content.userInfo,
            targetScene: response.targetScene,
            completionHandler: completionHandler
        )
    }

    nonisolated func userNotificationCenter(
        _: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let userInfo = notification.request.content.userInfo
        handleForegroundNotification(userInfo: userInfo, completionHandler: completionHandler)
    }

    nonisolated func handleNotificationResponse(
        actionIdentifier: String,
        userInfo: [AnyHashable: Any],
        targetScene: UIScene? = nil,
        completionHandler: @escaping () -> Void
    ) {
        let isDefault = actionIdentifier == UNNotificationDefaultActionIdentifier
        let payload = isDefault ? PushNotificationPayload(userInfo: userInfo) : nil
        nonisolated(unsafe) let completion = completionHandler
        Self.runOnMainActor {
            if let payload {
                let sceneID = targetScene?.session.persistentIdentifier ?? SceneDirectory.shared.frontmost?.id
                self.receiveNotificationResponse(payload, targetSceneID: sceneID)
            }
            completion()
        }
    }

    nonisolated func handleForegroundNotification(
        userInfo: [AnyHashable: Any],
        completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let payload = PushNotificationPayload(userInfo: userInfo)
        nonisolated(unsafe) let completion = completionHandler
        Self.runOnMainActor {
            completion(self.foregroundPresentationOptions(for: payload))
        }
    }

    private nonisolated static func runOnMainActor(_ work: @escaping @MainActor () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated(work)
        } else {
            DispatchQueue.main.async { MainActor.assumeIsolated(work) }
        }
    }
}

struct PushRegistrationKey: Hashable {
    let token: String
    let environment: APNsEnvironment
    let accountID: String
    let sessionFingerprint: String
}

let pushNotificationLogger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "pub.hackers.HackersPub",
    category: "push-notifications"
)
