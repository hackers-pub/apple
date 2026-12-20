import Foundation
@testable import HackersPub
import Testing
import UserNotifications

@MainActor
final class FakePushNotificationCenter: PushNotificationCenterClient {
    var status: UNAuthorizationStatus = .authorized
    var grantsAuthorization = true
    var deliveredIdentifiers: [String] = []
    private(set) var authorizationRequests = 0
    private(set) var removedDeliveredCount = 0
    private(set) var removedDeliveredIdentifierBatches: [[String]] = []
    private(set) var badgeCounts: [Int] = []

    func authorizationStatus() async -> UNAuthorizationStatus { status }

    func requestAuthorization() async throws -> Bool {
        authorizationRequests += 1
        if grantsAuthorization { status = .authorized }
        return grantsAuthorization
    }

    func deliveredNotificationIdentifiers() async -> [String] { deliveredIdentifiers }

    func removeAllDeliveredNotifications() {
        removedDeliveredCount += 1
        deliveredIdentifiers.removeAll()
    }

    func removeDeliveredNotifications(withIdentifiers identifiers: [String]) {
        removedDeliveredIdentifierBatches.append(identifiers)
        let removed = Set(identifiers)
        deliveredIdentifiers.removeAll { removed.contains($0) }
    }

    func setBadgeCount(_ count: Int) async throws { badgeCounts.append(count) }
}

@MainActor
final class FakePushRemoteRegistration: RemoteNotificationRegistrationTriggering {
    private(set) var count = 0
    func registerForRemoteNotifications() { count += 1 }
}

@MainActor
final class InMemoryPushRecordStore: PushRegistrationRecordStoring {
    var record: PushRegistrationRecord?
    private(set) var saveCount = 0
    func load() -> PushRegistrationRecord? { record }
    func save(_ record: PushRegistrationRecord) {
        saveCount += 1
        self.record = record
    }

    func clear() { record = nil }
}

@MainActor
final class PushTestEnvironment {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
    var apnsEnvironment: APNsEnvironment = .sandbox
}

/// Mirrors `AuthInterceptor`: validates the bound credential against the live token before "sending".
actor FakePushRegistrar: PushTargetRegistering {
    struct Sent: Equatable {
        let token: String
        let environment: APNsEnvironment
    }

    var liveToken: String?
    var holdsRequests = false
    var failsRequests = false
    var hangsUnregister = false
    private(set) var sent: [Sent] = []
    private(set) var unregistered: [String] = []
    private(set) var events: [String] = []
    private(set) var unboundRequests = 0
    private(set) var refusedRequests = 0
    private var held: [CheckedContinuation<Void, Never>] = []
    private var heldWaiters: [(Int, CheckedContinuation<Void, Never>)] = []

    func setLiveToken(_ token: String?) { liveToken = token }
    func setHoldsRequests(_ value: Bool) { holdsRequests = value }
    func setFailsRequests(_ value: Bool) { failsRequests = value }
    func setHangsUnregister(_ value: Bool) { hangsUnregister = value }

    func register(token: String, environment: APNsEnvironment) async throws {
        if holdsRequests {
            await withCheckedContinuation { continuation in
                held.append(continuation)
                notifyHeldWaiters()
            }
        }
        try validateBinding()
        if failsRequests { throw URLError(.notConnectedToInternet) }
        sent.append(Sent(token: token, environment: environment))
        events.append("register:\(token)")
    }

    func unregister(token: String) async throws {
        if hangsUnregister {
            try await Task.sleep(for: .seconds(30))
        }
        try validateBinding()
        if failsRequests { throw URLError(.timedOut) }
        unregistered.append(token)
        events.append("unregister:\(token)")
    }

    func waitForHeldRequests(_ count: Int) async {
        if held.count >= count { return }
        await withCheckedContinuation { heldWaiters.append((count, $0)) }
    }

    func heldCount() -> Int { held.count }

    func releaseHeldRequests() {
        let continuations = held
        held = []
        continuations.forEach { $0.resume() }
    }

    private func notifyHeldWaiters() {
        let ready = heldWaiters.filter { $0.0 <= held.count }
        heldWaiters.removeAll { $0.0 <= held.count }
        ready.forEach { $0.1.resume() }
    }

    private func validateBinding() throws {
        guard let binding = AuthRequestCredentialBinding.current else {
            unboundRequests += 1
            return
        }
        do {
            try binding.validate(liveToken)
        } catch {
            refusedRequests += 1
            throw error
        }
    }
}
