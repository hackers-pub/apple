import Foundation
@testable import HackersPub
import Testing

@MainActor
struct SignInChallengeStoreTests {
    @Test func remembersRequestedTokensUntilTheServerForgetsThem() throws {
        let suite = "SignInChallengeStoreTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var now = Date(timeIntervalSince1970: 1_800_000_000)
        let store = SignInChallengeStore(defaults: defaults, now: { now })

        store.remember(token: "AAAA")
        store.remember(token: "bbbb")

        // A new store stands for a relaunch while the person was reading the email.
        let relaunched = SignInChallengeStore(defaults: defaults, now: { now })
        #expect(relaunched.contains(token: "aaaa"))
        #expect(relaunched.contains(token: "bbbb"))
        #expect(!relaunched.contains(token: "cccc"))

        now += 12 * 60 * 60
        #expect(!relaunched.contains(token: "aaaa"))
    }

    @Test func requestingALinkMakesItThisDevicesOwnAndUsingItForgetsIt() async throws {
        let device = await AuthTestDevice(token: nil)
        device.server.reply(to: "LoginByUsernameMutation", .json("""
        {"data": {"loginByUsername": {"__typename": "LoginChallenge", "token": "requested"}}}
        """))
        device.server.reply(to: "CompleteLoginChallengeMutation", .json("""
        {"data": {"completeLoginChallenge": {"__typename": "Session", "id": "alice-token", "account": {
            "__typename": "Account", "id": "account-1", "username": "alice", "name": "Alice",
            "actor": {"__typename": "Actor", "id": "actor-1", "name": "Alice", "rawName": "Alice",
                "handle": "@alice@hackers.pub", "avatarUrl": "https://hackers.pub/avatar.png"},
            "handle": "@alice@hackers.pub"}}}}
        """))
        device.server.reply(to: "ViewerQuery", AuthTestServer.viewer())
        let manager = device.launch()
        await manager.loadSession()

        let token = try await manager.loginByUsername(username: "alice", verifyUrl: "x")
        #expect(manager.isRequestedChallenge(token: token))
        #expect(!manager.isRequestedChallenge(token: "someone-elses"))

        try await manager.completeLoginChallenge(token: token, code: "ABC123", expectedSession: manager.sessionIdentity)
        #expect(manager.currentAccount?.id == "account-1")
        #expect(!manager.isRequestedChallenge(token: token))
    }

    @Test(arguments: [
        ("LoginRateLimitedError\", \"retryAfter\": 42", AuthError.rateLimited(retryAfter: 42)),
        ("EmailLoginUnavailableError\", \"emailLoginUnavailable\": true", .emailLoginUnavailable),
        ("LoginEmailDeliveryFailedError\", \"emailDeliveryFailed\": true", .emailDeliveryFailed)
    ] as [(String, AuthError)])
    func refusalsSayWhy(result: String, expected: AuthError) async {
        let device = await AuthTestDevice(token: nil)
        device.server.reply(
            to: "LoginByUsernameMutation",
            .json("{\"data\": {\"loginByUsername\": {\"__typename\": \"\(result)}}}")
        )

        await #expect(throws: expected) {
            try await device.launch().loginByUsername(username: "alice", verifyUrl: "x")
        }
    }
}
