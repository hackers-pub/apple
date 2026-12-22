import Foundation
@testable import HackersPub
import Testing

struct GuestEngagementToolbarWiringTests {
    @Test func postShareGestureRequestsConfirmationButConfirmAndRetryPerformToggle() throws {
        let source = try #require(toolbarSources().first)
        #expect(source.contains("case .toggleShare:\n            requestShareToggle()"))

        let alert = try #require(source.range(of: "\"share.error.title\""))
        let nextAlert = try #require(source[alert.upperBound...].range(of: ".alert("))
        let retry = source[alert.upperBound ..< nextAlert.lowerBound]
        #expect(retry.contains("Button(NSLocalizedString(\"common.retry\", comment: \"Retry\")) {"))
        #expect(retry.contains("performShareToggle()"))
        #expect(!retry.contains("requestShareToggle()"))

        let dialog = try #require(source.range(of: "isPresented: $showingShareConfirmation,"))
        let nextDialog = try #require(source[dialog.upperBound...].range(of: ".confirmationDialog("))
        let confirm = source[dialog.upperBound ..< nextDialog.lowerBound]
        #expect(confirm.contains("\"share.confirm.shareAction\""))
        #expect(confirm.contains("performShareToggle()"))
        #expect(!confirm.contains("requestShareToggle()"))
    }

    @Test func guestShareGesturesAlwaysResolveToThePublicSharesRoute() {
        for actionsSwapped in [false, true] {
            for isAlternateAction in [false, true] {
                #expect(
                    PostEngagementAccessPolicy.share(
                        isAuthenticated: false,
                        actionsSwapped: actionsSwapped,
                        isAlternateAction: isAlternateAction,
                        postID: "post"
                    ) == .viewShares(postID: "post")
                )
            }
        }
    }

    @Test func authenticatedShareGesturesRetainTheirConfiguredToggleAndPublicRoutes() {
        #expect(
            PostEngagementAccessPolicy.share(
                isAuthenticated: true,
                actionsSwapped: false,
                isAlternateAction: false,
                postID: "post"
            ) == .toggleShare(postID: "post")
        )
        #expect(
            PostEngagementAccessPolicy.share(
                isAuthenticated: true,
                actionsSwapped: false,
                isAlternateAction: true,
                postID: "post"
            ) == .viewShares(postID: "post")
        )
    }

    private func toolbarSources() throws -> [String] {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        return try ["PostView.swift", "PostDetailView.swift"].map { name in
            try String(
                contentsOf: root.appending(path: "HackersPub/Views/\(name)"),
                encoding: .utf8
            )
        }
    }
}
