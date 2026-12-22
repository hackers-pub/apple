import Foundation
@testable import HackersPub
import Testing

@MainActor
struct SceneLinkOpenerTests {
    private final class Authentication: DeepLinkAuthenticating {
        var isAuthenticated = true
        var sessionIdentity = AuthSessionIdentity(token: "token", generation: 0)
        private(set) var completions = 0

        func isRequestedChallenge(token _: String) -> Bool {
            true
        }

        func completeLoginChallenge(
            token _: String,
            code _: String,
            expectedSession _: AuthSessionIdentity
        ) async throws {
            completions += 1
        }
    }

    private let authentication = Authentication()
    private let navigation = NavigationCoordinator()
    private let router = ExternalURLRouter(systemOpener: { _ in })
    private let postURL = URL(string: "https://hackers.pub/@bob/8a68d305-54a1-4d17-b7cd-73428d8fa947")!

    private func makeOpener(
        resolvePostID: @escaping (String) async throws -> String? = { _ in "post" }
    ) -> SceneLinkOpener {
        SceneLinkOpener(
            authManager: authentication,
            navigationCoordinator: navigation,
            externalURLRouter: router,
            resolvePostID: resolvePostID
        )
    }

    @Test(arguments: [AppTab.notifications, .bookmarks, .search])
    func pagesOfThisServerOpenOnTheCurrentTab(tab: AppTab) async {
        navigation.setCurrentTab(tab)
        let opener = makeOpener(resolvePostID: { [navigation] _ in
            #expect(navigation.isResolvingActivityPubRoute)
            return "post"
        })

        #expect(await opener.open(URL(string: "https://hackers.pub/@bob")!) == .openedInApp)
        #expect(await opener.open(postURL) == .openedInApp)

        #expect(navigation.currentTab == tab)
        #expect(navigation.paths == [tab: [.profile(handle: "bob@hackers.pub"), .post(id: "post")]])
        #expect(!navigation.isResolvingActivityPubRoute)
        #expect(!navigation.hasRequestedTab)
        #expect(router.destination == nil)
    }

    @Test func aNarrowWindowKeepsTheBookmarksOpen() {
        navigation.setCurrentTab(.bookmarks)
        navigation.push(.post(id: "post"))

        navigation.leaveBookmarksTab()

        #expect(navigation.currentTab == .timeline)
        #expect(navigation.path == [.bookmarks, .post(id: "post")])
        #expect(!navigation.hasPath(for: .bookmarks))

        navigation.setCurrentTab(.news)
        navigation.leaveBookmarksTab()
        #expect(navigation.currentTab == .news)
    }

    @Test func aPostThatCannotBeResolvedOpensInTheBrowser() async {
        #expect(await makeOpener(resolvePostID: { _ in nil }).open(postURL) == .openedInBrowser)
        #expect(router.destination?.url == postURL)
        #expect(navigation.paths.isEmpty)
    }

    @Test func aPostDoesNotOpenOnATabThePersonHasLeft() async {
        navigation.setCurrentTab(.bookmarks)
        let opener = makeOpener(resolvePostID: { [navigation] _ in
            navigation.setCurrentTab(.news)
            return "post"
        })

        _ = await opener.open(postURL)

        #expect(navigation.currentTab == .news)
        #expect(navigation.paths.isEmpty)
    }

    @Test func otherPagesOpenInTheBrowser() async {
        let url = URL(string: "https://remote.example/@zoe")!
        router.useInAppBrowser = true

        #expect(await makeOpener().open(url) == .openedInBrowser)
        #expect(router.destination?.url == url)
    }

    @Test(arguments: [
        "https://hackers.pub/sign/in/token?code=ABC123",
        "hackerspub://verify?token=token&code=ABC123",
        "hackerspub://open?url=https%3A%2F%2Fhackers.pub%2Fsign%2Fin%2Ftoken%3Fcode%3DABC123",
        "hackerspub://unknown",
        "javascript:alert(1)",
        "file:///etc/passwd"
    ])
    func contentCannotSignInOrOpenUnsafeLinks(link: String) async throws {
        let url = try #require(URL(string: link))
        authentication.isAuthenticated = false
        authentication.sessionIdentity = AuthSessionIdentity(token: nil, generation: 0)

        #expect(await makeOpener().open(url) == .rejected)
        // The renderers' older path must be just as strict.
        let task = DeepLinkNavigator.open(
            url,
            authManager: authentication,
            navigationCoordinator: navigation,
            externalURLRouter: router
        )
        await task?.value

        #expect(authentication.completions == 0)
        #expect(navigation.rootError == nil)
        #expect(router.destination == nil)
    }

    #if DEBUG
        @Test func onlyTheConfiguredServersPagesCountAsInApp() async {
            await E2ELaunchConfiguration.$scopedOverride.withValue(.local()) {
                #expect(await makeOpener().open(URL(string: "http://localhost:18620/@bob")!) == .openedInApp)
                #expect(navigation.path == [.profile(handle: "bob@localhost:18620")])
                #expect(await makeOpener().open(URL(string: "https://hackers.pub/@bob")!) == .rejected)
                #expect(await makeOpener().open(URL(string: "http://localhost:9/@bob")!) == .openedInBrowser)
                #expect(navigation.path.count == 1)
            }
        }
    #endif
}
