import Foundation

/// Where a tapped push notification should take the viewer.
enum PushNotificationRoute: Equatable, Sendable {
    case post(nodeID: String)
    case profile(handle: String)
    case notifications

    static let supportedPayloadVersion = 1

    static func parse(userInfo: [AnyHashable: Any], currentAccountNodeID: String?) -> PushNotificationRoute {
        PushNotificationPayload(userInfo: userInfo).route(currentAccountNodeID: currentAccountNodeID)
    }
}

/// The routing fields of an APNs payload (contract v1), copied out of the non-`Sendable` `userInfo`
/// so a tap can be stored before authentication finishes loading and resolved afterwards.
struct PushNotificationPayload: Equatable, Sendable {
    let version: Int?
    let type: String?
    let accountNodeID: String?
    let actorHandle: String?
    let postNodeID: String?

    private static let postTypes: Set<String> = [
        "mention",
        "reply",
        "quote",
        "share",
        "react",
        "shared_post_updated",
        "quoted_post_updated",
        "poll_ended"
    ]

    init(
        version: Int?,
        type: String?,
        accountNodeID: String?,
        actorHandle: String?,
        postNodeID: String?
    ) {
        self.version = version
        self.type = type
        self.accountNodeID = accountNodeID
        self.actorHandle = actorHandle
        self.postNodeID = postNodeID
    }

    init(userInfo: [AnyHashable: Any]) {
        self.init(
            version: Self.integer(userInfo["v"]),
            type: Self.string(userInfo["type"]),
            accountNodeID: Self.string(userInfo["accountNodeId"]),
            actorHandle: Self.string(userInfo["actorHandle"]),
            postNodeID: Self.string(userInfo["postNodeId"])
        )
    }

    /// Content is only opened when the payload targets the signed-in account; every other case
    /// falls back to the notifications tab.
    func route(currentAccountNodeID: String?) -> PushNotificationRoute {
        guard let version, version >= 1, version <= PushNotificationRoute.supportedPayloadVersion else {
            return .notifications
        }
        guard let currentAccountNodeID, let accountNodeID, accountNodeID == currentAccountNodeID else {
            return .notifications
        }
        guard let type else { return .notifications }
        if type == "follow" {
            guard let handle = actorHandle.flatMap(HackersPubURLRouter.normalizedHandleValue) else {
                return .notifications
            }
            return .profile(handle: handle)
        }
        if Self.postTypes.contains(type) {
            guard let postNodeID else { return .notifications }
            return .post(nodeID: postNodeID)
        }
        return .notifications
    }

    private static func string(_ value: Any?) -> String? {
        guard let string = value as? String else { return nil }
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func integer(_ value: Any?) -> Int? {
        switch value {
        case let value as NSNumber:
            // Booleans bridge to NSNumber; they are never a version.
            guard CFGetTypeID(value) != CFBooleanGetTypeID() else { return nil }
            let double = value.doubleValue
            guard double.rounded() == double, abs(double) < Double(Int32.max) else { return nil }
            return value.intValue
        case let value as Int:
            return value
        case let value as String:
            return Int(value.trimmingCharacters(in: .whitespacesAndNewlines))
        default:
            return nil
        }
    }
}
