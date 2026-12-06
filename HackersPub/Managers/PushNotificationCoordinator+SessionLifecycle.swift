import Foundation

/// The push side of the session lifecycle, invoked by `AuthManager` around sign-out and local
/// session invalidation.
@MainActor
protocol PushSessionLifecycleHandling: AnyObject {
    /// Best-effort removal of this device's push target while `sessionToken` is still the live
    /// credential. Must return within `timeout`.
    func unregisterBeforeSignOut(sessionToken: String, timeout: Duration) async
    /// The local session ended (explicit sign-out, server invalidation, or replayed cleanup).
    /// Must be idempotent.
    func sessionEnded() async
}

extension PushNotificationCoordinator: PushSessionLifecycleHandling {
    func unregisterBeforeSignOut(sessionToken: String, timeout: Duration) async {
        await unregisterCurrentDevice(sessionToken: sessionToken, timeout: timeout)
    }

    func sessionEnded() async {
        await sessionDidChange(nil)
        await clearLocalState()
    }
}
