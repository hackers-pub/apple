import Foundation
import os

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

    /// Best-effort removal of this device's push target for the session that is about to end.
    /// Blocks new registrations for the ending session and drains in-flight registrations for it
    /// before unregistering, all within `timeout`. Replacement sessions remain independent.
    func unregisterCurrentDevice(sessionToken: String, timeout: Duration) async {
        let fingerprint = Self.sessionFingerprint(sessionToken)
        endingSessionFingerprints.insert(fingerprint)

        let matchingInFlight = inFlightRegistrations.filter { $0.key.sessionFingerprint == fingerprint }
        let inFlightTasks = Array(matchingInFlight.values)
        var tokens: [String] = []
        if let primaryToken = deviceToken ?? recordStore.load()?.token, !primaryToken.isEmpty {
            tokens.append(primaryToken)
        }
        for key in matchingInFlight.keys where !tokens.contains(key.token) {
            tokens.append(key.token)
        }
        guard !tokens.isEmpty else { return }

        let registrar = registrar
        let binding = Self.credentialBinding(sessionToken: sessionToken)
        let work = Task<Void, any Error> {
            for task in inFlightTasks {
                await task.value
            }
            try Task.checkCancellation()
            try await AuthRequestCredentialBinding.$current.withValue(binding) {
                var firstError: (any Error)?
                for token in tokens {
                    try Task.checkCancellation()
                    do {
                        try await registrar.unregister(token: token)
                    } catch {
                        firstError = firstError ?? error
                    }
                }
                if let firstError {
                    throw firstError
                }
            }
        }
        let completed = await Self.waitForCompletion(of: work, timeout: timeout)
        if !completed {
            work.cancel()
            for task in inFlightTasks {
                task.cancel()
            }
            pushNotificationLogger.info("APNs unregistration timed out")
        } else if case let .failure(error) = await work.result {
            pushNotificationLogger.error(
                "APNs unregistration failed: \(String(describing: error), privacy: .public)"
            )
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
