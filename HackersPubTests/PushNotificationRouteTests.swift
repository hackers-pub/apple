import Foundation
@testable import HackersPub
import Testing

struct PushNotificationRouteTests {
    private let viewer = "QWNjb3VudDowMTk1ZjRmNi0wMDAwLTcwMDAtODAwMC0wMDAwMDAwMDAwMDE="
    private let postNodeID = "Tm90ZTowMTk1ZjRmNi0wMDAwLTcwMDAtODAwMC0wMDAwMDAwMDAwMDI="

    private func payload(
        type: String?,
        version: Any? = 1,
        account: String? = nil,
        actorHandle: String? = nil,
        postNodeID: String? = nil
    ) -> [AnyHashable: Any] {
        var info: [AnyHashable: Any] = [
            "aps": ["alert": ["title": "t", "body": "b"], "badge": 3],
            "notificationId": "0195f4f6-0000-7000-8000-0000000000ff",
            "accountNodeId": account ?? viewer,
            "emoji": NSNull()
        ]
        if let version { info["v"] = version }
        if let type { info["type"] = type }
        if let actorHandle { info["actorHandle"] = actorHandle }
        if let postNodeID { info["postNodeId"] = postNodeID }
        return info
    }

    private func route(_ info: [AnyHashable: Any], viewer: String? = nil) -> PushNotificationRoute {
        PushNotificationRoute.parse(userInfo: info, currentAccountNodeID: viewer ?? self.viewer)
    }

    @Test(arguments: [
        "mention", "reply", "quote", "share", "react",
        "shared_post_updated", "quoted_post_updated", "poll_ended"
    ])
    func postTypesOpenThePost(type: String) {
        #expect(route(payload(type: type, postNodeID: postNodeID)) == .post(nodeID: postNodeID))
        #expect(route(payload(type: type)) == .notifications)
        #expect(route(payload(type: type, postNodeID: "")) == .notifications)
    }

    @Test func followOpensTheNormalizedActorProfile() {
        let remote = PushNotificationRoute.profile(handle: "alice@example.com")
        #expect(route(payload(type: "follow", actorHandle: "@alice@example.com")) == remote)
        #expect(route(payload(type: "follow", actorHandle: "alice@example.com")) == remote)
        #expect(route(payload(type: "follow", actorHandle: "@bob")) == .profile(handle: "bob@hackers.pub"))
        #expect(route(payload(type: "follow", actorHandle: "bob")) == .profile(handle: "bob@hackers.pub"))
        #expect(route(payload(type: "follow")) == .notifications)
        #expect(route(payload(type: "follow", actorHandle: "@")) == .notifications)
        #expect(route(payload(type: "follow", actorHandle: "   ")) == .notifications)
        // A follow payload never opens a post even when one is present.
        #expect(route(payload(type: "follow", postNodeID: postNodeID)) == .notifications)
    }

    @Test func handleNormalizationMatchesDeepLinks() {
        for handle in ["@alice", "alice", "@alice@example.com", "alice@example.com"] {
            #expect(
                route(payload(type: "follow", actorHandle: handle))
                    == .profile(handle: HackersPubURLRouter.normalizedHandleValue(handle) ?? "")
            )
        }
    }

    @Test(arguments: ["", "unknown", "FOLLOW", "Mention", "pollEnded", "sharedPostUpdated", "admin"])
    func unknownTypesOpenNotifications(type: String) {
        #expect(route(payload(type: type, actorHandle: "@alice", postNodeID: postNodeID)) == .notifications)
    }

    @Test func missingOrNonStringTypeOpensNotifications() {
        #expect(route(payload(type: nil, actorHandle: "@alice", postNodeID: postNodeID)) == .notifications)
        var info = payload(type: nil, postNodeID: postNodeID)
        info["type"] = 3
        #expect(route(info) == .notifications)
    }

    @Test func versionGate() {
        let expected = .post(nodeID: postNodeID) as PushNotificationRoute
        #expect(route(payload(type: "reply", version: 1, postNodeID: postNodeID)) == expected)
        #expect(route(payload(type: "reply", version: NSNumber(value: 1), postNodeID: postNodeID)) == expected)
        #expect(route(payload(type: "reply", version: NSNumber(value: 1.0), postNodeID: postNodeID)) == expected)
        #expect(route(payload(type: "reply", version: "1", postNodeID: postNodeID)) == expected)
        #expect(route(payload(type: "reply", version: nil, postNodeID: postNodeID)) == .notifications)
        #expect(route(payload(type: "reply", version: 2, postNodeID: postNodeID)) == .notifications)
        #expect(route(payload(type: "reply", version: "2", postNodeID: postNodeID)) == .notifications)
        #expect(route(payload(type: "reply", version: 0, postNodeID: postNodeID)) == .notifications)
        #expect(route(payload(type: "reply", version: 1.5, postNodeID: postNodeID)) == .notifications)
        #expect(route(payload(type: "reply", version: true, postNodeID: postNodeID)) == .notifications)
        #expect(route(payload(type: "reply", version: "one", postNodeID: postNodeID)) == .notifications)
    }

    @Test func otherAccountsAndSignedOutViewersOpenNotifications() {
        let other = "QWNjb3VudDowMTk1ZjRmNi0wMDAwLTcwMDAtODAwMC0wMDAwMDAwMDAwOTk="
        let reply = payload(type: "reply", account: other, postNodeID: postNodeID)
        #expect(route(reply) == .notifications)
        #expect(PushNotificationRoute.parse(userInfo: reply, currentAccountNodeID: nil) == .notifications)

        let own = payload(type: "reply", postNodeID: postNodeID)
        #expect(PushNotificationRoute.parse(userInfo: own, currentAccountNodeID: nil) == .notifications)
        let follow = payload(type: "follow", actorHandle: "@alice")
        #expect(PushNotificationRoute.parse(userInfo: follow, currentAccountNodeID: nil) == .notifications)

        var missingAccount = own
        missingAccount["accountNodeId"] = nil
        #expect(route(missingAccount) == .notifications)
    }

    @Test func payloadSnapshotResolvesAgainstTheAccountAtDispatchTime() {
        let snapshot = PushNotificationPayload(userInfo: payload(type: "reply", postNodeID: postNodeID))
        #expect(snapshot.route(currentAccountNodeID: nil) == .notifications)
        #expect(snapshot.route(currentAccountNodeID: viewer) == .post(nodeID: postNodeID))
    }
}
