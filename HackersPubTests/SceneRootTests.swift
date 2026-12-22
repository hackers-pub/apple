import Foundation
@testable import HackersPub
import SwiftUI
import Testing
import UIKit

@MainActor
struct SceneRootTests {
    @Test func twoRootsHoldIndependentCoordinatorsAndBrowserSheets() async throws {
        let first = try await hostRoot()
        let second = try await hostRoot()

        #expect(first.scene !== second.scene)
        #expect(first.navigation === first.scene.navigation)
        #expect(first.router === first.scene.externalURLRouter)

        first.navigation.navigateToPost(id: "post", on: .news)
        first.router.openInApp(URL(string: "https://remote.example/page")!)

        #expect(first.navigation.currentTab == .news)
        #expect(first.router.destination != nil)
        #expect(second.navigation.currentTab == .timeline)
        #expect(second.navigation.paths.isEmpty)
        #expect(second.router.destination == nil)
    }

    @Test func linksWithoutAWindowOpenInTheMostRecentlyFocusedOne() {
        let directory = SceneDirectory()
        let (first, second) = (SceneState(directory: directory), SceneState(directory: directory))
        let shared = ExternalURLRouter(forwardingTo: { directory.frontmost?.externalURLRouter })
        let url = URL(string: "https://remote.example/page")!
        first.attach(id: "first")
        second.attach(id: "second")

        first.focus()
        shared.openInApp(url)

        #expect(first.externalURLRouter.destination?.url == url)
        #expect(second.externalURLRouter.destination == nil)
        #expect(shared.destination == nil)

        first.isInBackground = true
        #expect(directory.frontmost === second)
    }

    @Test func aClosedOrBackgroundWindowDoesNotCountAsShowingNotifications() {
        let directory = SceneDirectory()
        let open = SceneState(directory: directory)
        open.attach(id: "open")
        var other: SceneState? = SceneState(directory: directory)
        other?.attach(id: "other")

        #expect(!directory.isNotificationsListVisible)
        other?.isNotificationsListVisible = true
        #expect(directory.isNotificationsListVisible)
        other?.isInBackground = true
        #expect(!directory.isNotificationsListVisible)
        other?.isInBackground = false
        other = nil
        #expect(!directory.isNotificationsListVisible)
        #expect(directory.frontmost === open)
    }

    private struct HostedRoot {
        let window: UIWindow
        let scene: SceneState
        let navigation: NavigationCoordinator
        let router: ExternalURLRouter
    }

    private func hostRoot() async throws -> HostedRoot {
        let windowScene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: windowScene)
        return await withCheckedContinuation { continuation in
            let root = SceneRoot {
                EnvironmentProbe { scene, navigation, router in
                    continuation.resume(
                        returning: HostedRoot(window: window, scene: scene, navigation: navigation, router: router)
                    )
                }
            }
            window.rootViewController = UIHostingController(rootView: root.environment(AuthManager.shared))
            window.isHidden = false
        }
    }
}

private struct EnvironmentProbe: View {
    @Environment(SceneState.self) private var scene
    @Environment(NavigationCoordinator.self) private var navigation
    @Environment(ExternalURLRouter.self) private var router
    let onAppear: (SceneState, NavigationCoordinator, ExternalURLRouter) -> Void

    var body: some View {
        Color.clear.onAppear { onAppear(scene, navigation, router) }
    }
}
