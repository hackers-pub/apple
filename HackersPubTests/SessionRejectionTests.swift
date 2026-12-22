import Apollo
import Foundation
@testable import HackersPub
import Testing

/// A session can be ended from another device while the app is running.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SessionRejectionTests {
    private let viewerQuery = "ViewerQuery"
    private let unreadQuery = "NotificationUnreadCountQuery"
    private let guestAnswer = AuthTestServer.Reply.json(#"{"data": {"viewer": null}}"#)

    private func signedInDevice() async -> (device: AuthTestDevice, manager: AuthManager) {
        let device = await AuthTestDevice(token: "alice-token")
        device.server.reply(to: viewerQuery, AuthTestServer.viewer())
        let manager = device.launch()
        await manager.loadSession()
        return (device, manager)
    }

    private func fetchUnreadCount(_ device: AuthTestDevice) async {
        _ = try? await device.client?.fetch(
            query: HackersPub.NotificationUnreadCountQuery(),
            cachePolicy: .networkOnly
        )
    }

    private func waitForSignOut(_ manager: AuthManager) async {
        while manager.isAuthenticated {
            await Task.yield()
        }
    }

    @Test(arguments: [
        AuthTestServer.Reply.json(#"{"data": {"viewer": null}}"#),
        .json("Unauthorized", status: 401),
        // What the personal timeline and the bookmarks answer.
        .json("""
        {"data": null, "errors": [{"message": "Authentication required.",
            "extensions": {"code": "AUTHENTICATION_REQUIRED"}}]}
        """)
    ])
    func anyRequestCanFindOutThatTheSessionEnded(reply: AuthTestServer.Reply) async {
        let (device, manager) = await signedInDevice()
        await device.leaveDrafts()
        device.server.reply(to: unreadQuery, reply)
        device.server.reply(to: viewerQuery, guestAnswer)

        await fetchUnreadCount(device)
        await waitForSignOut(manager)

        #expect(manager.accountIdentity == nil)
        #expect(device.server.requests(viewerQuery).count == 2)
        #expect(await device.hasDraft(of: "account-1"))
    }

    @Test func aRefusedMutationFindsOutToo() async {
        let (device, manager) = await signedInDevice()
        device.server.reply(to: "BookmarkPostMutation", .json("""
        {"data": {"bookmarkPost": {"__typename": "NotAuthenticatedError", "notAuthenticated": ""}}}
        """))
        device.server.reply(to: viewerQuery, guestAnswer)

        _ = try? await device.client?.perform(mutation: HackersPub.BookmarkPostMutation(postId: "post-1"))
        await waitForSignOut(manager)

        #expect(device.server.requests(viewerQuery).count == 2)
    }

    /// Only the answer about the viewer ends the session.
    @Test func aSessionTheServerStillKnowsStays() async {
        let (device, manager) = await signedInDevice()
        device.server.reply(to: unreadQuery, guestAnswer)
        device.server.reply(to: viewerQuery, AuthTestServer.viewer(), AuthTestServer.viewer())

        await fetchUnreadCount(device)
        await device.server.waitForRequest(viewerQuery, count: 2)
        // Gives the app time to handle that answer.
        await manager.fetchViewer()

        #expect(manager.isAuthenticated)
        #expect(manager.currentAccount?.id == "account-1")
    }

    @Test func severalRejectedRequestsAskOnce() async {
        let (device, manager) = await signedInDevice()
        device.server.reply(to: unreadQuery, guestAnswer, guestAnswer, guestAnswer)
        device.server.reply(to: viewerQuery, .stall)

        for _ in 1 ... 3 {
            await fetchUnreadCount(device)
        }
        await device.server.waitForRequest(viewerQuery, count: 2)

        #expect(device.server.requests(viewerQuery).count == 2)
        #expect(manager.isAuthenticated)
        device.server.failStalledRequests()
    }

    @Test(arguments: [
        AuthTestServer.Reply.json(#"{"data": {"viewer": null}, "errors": [{"message": "Internal error"}]}"#),
        .json("Busy", status: 503),
        .failure(.notConnectedToInternet)
    ])
    func otherFailuresAreNoSign(reply: AuthTestServer.Reply) async {
        let (device, manager) = await signedInDevice()
        device.server.reply(to: unreadQuery, reply)

        await fetchUnreadCount(device)
        await Task.yield()

        #expect(device.server.requests(viewerQuery).count == 1)
        #expect(manager.isAuthenticated)
    }

    @Test func theNextAccountIsWatchedAsWell() async throws {
        let (device, manager) = await signedInDevice()
        await manager.signOut()
        device.server.reply(
            to: viewerQuery,
            AuthTestServer.viewer(id: "account-2", username: "bob"),
            guestAnswer
        )
        try await manager.persistAndInstallSession("bob-token")
        #expect(manager.accountIdentity?.username == "bob")
        device.server.reply(to: unreadQuery, guestAnswer)

        await fetchUnreadCount(device)
        await waitForSignOut(manager)

        #expect(manager.accountIdentity == nil)
    }
}
