import Foundation
import UIKit
import UserNotifications

/// What this device last registered with the backend. The session token itself is never stored;
/// only its SHA-256 fingerprint is kept to detect a session change.
struct PushRegistrationRecord: Codable, Equatable, Sendable {
    let token: String
    let environment: APNsEnvironment
    let accountID: String
    let sessionFingerprint: String
    let registeredAt: Date
}

/// Registers and unregisters this device's APNs token with the backend.
protocol PushTargetRegistering: Sendable {
    func register(token: String, environment: APNsEnvironment) async throws
    func unregister(token: String) async throws
}

/// Placeholder until the GraphQL-backed registrar is injected; it never contacts the network.
struct NoopPushTargetRegistrar: PushTargetRegistering {
    func register(token _: String, environment _: APNsEnvironment) async throws {}
    func unregister(token _: String) async throws {}
}

@MainActor
protocol PushNotificationCenterClient {
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization() async throws -> Bool
    func deliveredNotificationIdentifiers() async -> [String]
    func removeAllDeliveredNotifications()
    func removeDeliveredNotifications(withIdentifiers identifiers: [String])
    func setBadgeCount(_ count: Int) async throws
}

@MainActor
struct LivePushNotificationCenterClient: PushNotificationCenterClient {
    func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    func requestAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])
    }

    func deliveredNotificationIdentifiers() async -> [String] {
        await UNUserNotificationCenter.current().deliveredNotifications().map(\.request.identifier)
    }

    func removeAllDeliveredNotifications() {
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    }

    func removeDeliveredNotifications(withIdentifiers identifiers: [String]) {
        guard !identifiers.isEmpty else { return }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    func setBadgeCount(_ count: Int) async throws {
        try await UNUserNotificationCenter.current().setBadgeCount(count)
    }
}

@MainActor
protocol RemoteNotificationRegistrationTriggering {
    func registerForRemoteNotifications()
}

@MainActor
struct LiveRemoteNotificationTrigger: RemoteNotificationRegistrationTriggering {
    func registerForRemoteNotifications() {
        UIApplication.shared.registerForRemoteNotifications()
    }
}

@MainActor
protocol PushRegistrationRecordStoring {
    func load() -> PushRegistrationRecord?
    func save(_ record: PushRegistrationRecord)
    func clear()
}

@MainActor
struct UserDefaultsPushRegistrationRecordStore: PushRegistrationRecordStoring {
    static let defaultKey = "pushRegistrationRecord.v1"

    let defaults: UserDefaults
    let key: String

    init(defaults: UserDefaults = .standard, key: String = Self.defaultKey) {
        self.defaults = defaults
        self.key = key
    }

    func load() -> PushRegistrationRecord? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(PushRegistrationRecord.self, from: data)
    }

    func save(_ record: PushRegistrationRecord) {
        guard let data = try? JSONEncoder().encode(record) else { return }
        defaults.set(data, forKey: key)
    }

    func clear() {
        defaults.removeObject(forKey: key)
    }
}

enum PushRegistrationError: Error, Equatable {
    /// The live session no longer matches the session the request was started for; the request
    /// was refused before it was sent.
    case sessionChanged
}
