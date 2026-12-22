//
//  HackersPubApp.swift
//  HackersPub
//
//  Created by Jihyeok Seo on 9/26/25.
//

import Kingfisher
import SentrySwift
import SwiftUI

@main
struct HackersPubApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var authManager = AuthManager.shared
    @State private var navigationCoordinator = NavigationCoordinator()
    @State private var notificationReadState = NotificationReadState()
    @State private var fontSettings = FontSettingsManager.shared
    @State private var externalURLRouter = ExternalURLRouter.shared
    @State private var browserSheetPresentation = BrowserSheetPresentationAdapter(router: .shared)

    init() {
        #if DEBUG
            E2ELaunchConfiguration.installAtLaunch()
        #endif
        setupSentry()
        UserDefaults.standard.register(defaults: [
            "markdownMaxLength": 300
        ])
        setupImageCache()
        // Install before ContentView reports the first session so registration uses the API.
        PushNotificationCoordinator.shared.registrar = GraphQLPushTargetRegistrar()
    }

    var body: some Scene {
        WindowGroup {
            SentryTracedView("Home") {
                #if DEBUG
                    E2EPreparationGate { ContentView() }
                #else
                    ContentView()
                #endif
            }
                .environment(authManager)
                .environment(navigationCoordinator)
                .environment(notificationReadState)
                .environment(externalURLRouter)
                .environmentObject(fontSettings)
                .onOpenURL { url in
                    handleURL(url)
                }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    guard let url = activity.webpageURL else { return }
                    handleURL(url)
                }
                .background {
                    if let presentation = browserSheetPresentation.presentation {
                        BrowserSheetPresenter(presentation: presentation)
                            .id(presentation.id)
                    }
                }
        }
    }

    private func handleURL(_ url: URL) {
        DeepLinkNavigator.open(
            url,
            authManager: authManager,
            navigationCoordinator: navigationCoordinator,
            externalURLRouter: externalURLRouter
        )
    }

    private func setupImageCache() {
        let cache = Kingfisher.ImageCache.default
        cache.memoryStorage.config.countLimit = 50
    }

    private func setupSentry() {
        #if DEBUG
            guard E2ELaunchConfiguration.current == nil else { return }
        #endif
        guard let dsn = Bundle.main.object(forInfoDictionaryKey: "SentryDSN") as? String,
              !dsn.isEmpty else { return }
        let gitCommit = Bundle.main.object(forInfoDictionaryKey: "SentryGitCommit") as? String

        SentrySDK.start { options in
            options.dsn = dsn
            if let gitCommit, !gitCommit.isEmpty {
                options.initialScope = { @Sendable scope in
                    scope.setTag(value: gitCommit, key: "git_commit")
                    return scope
                }
            }
#if DEBUG
            options.environment = "development"
            options.tracesSampleRate = 1.0
#else
            options.environment = "production"
            options.tracesSampleRate = 0.1
#endif
#if os(iOS)
            if !ProcessInfo.processInfo.isiOSAppOnMac {
                options.sessionReplay.onErrorSampleRate = 0.1
            }
#endif
        }
#if DEBUG
        SentrySDK.logger.info("Hackers' Pub started")
#endif
    }
}

private struct BrowserSheetPresenter: View {
    let presentation: BrowserSheetPresentation

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .sheet(
                item: presentation.destinationBinding,
                onDismiss: presentation.onDismiss
            ) { destination in
                InAppBrowserSheetView(url: destination.url)
            }
    }
}

enum NavigationDestination: Hashable {
    case profile(handle: String)
    case post(id: String)
    case newsStory(id: String)
}

struct SearchRequest: Identifiable, Equatable {
    let id = UUID()
    let query: String
}

enum AppTab: String {
    case timeline
    case notifications
    case news
    case explore
    case bookmarks
    case search
    case local
    case global
    case signIn
}

enum AppTabSelectionPolicy {
    static func defaultTab(isAuthenticated: Bool) -> AppTab {
        isAuthenticated ? .timeline : .local
    }

    static func isSelectable(_ tab: AppTab, isAuthenticated: Bool) -> Bool {
        if isAuthenticated {
            return [.timeline, .notifications, .news, .explore, .bookmarks, .search].contains(tab)
        }

        return [.local, .global, .news, .search, .signIn].contains(tab)
    }

    static func normalized(_ tab: AppTab?, isAuthenticated: Bool) -> AppTab {
        guard let tab, isSelectable(tab, isAuthenticated: isAuthenticated) else {
            return defaultTab(isAuthenticated: isAuthenticated)
        }
        return tab
    }

    static func signInVerificationDestination(isAuthenticated: Bool, currentTab: AppTab) -> AppTab {
        guard !isAuthenticated else {
            return normalized(currentTab, isAuthenticated: true)
        }
        return .signIn
    }
}

enum NavigationRootError: Identifiable, Equatable {
    case signInVerificationFailed
    case signInVerificationAlreadySignedIn
    case signInVerificationSessionChanged
    case activityPubRequiresSignIn(url: String)
    case activityPubResolutionFailed(url: String)
    case activityPubNetworkError(pageURL: String, activityPubURL: String?)

    var id: String {
        switch self {
        case .signInVerificationFailed:
            return "signInVerificationFailed"
        case .signInVerificationAlreadySignedIn:
            return "signInVerificationAlreadySignedIn"
        case .signInVerificationSessionChanged:
            return "signInVerificationSessionChanged"
        case let .activityPubRequiresSignIn(url):
            return "activityPubRequiresSignIn:\(url)"
        case let .activityPubResolutionFailed(url):
            return "activityPubResolutionFailed:\(url)"
        case let .activityPubNetworkError(pageURL, activityPubURL):
            return "activityPubNetworkError:\(pageURL):\(activityPubURL ?? "")"
        }
    }

    var title: String {
        switch self {
        case .signInVerificationFailed:
            return NSLocalizedString("signIn.verificationFailed.title", comment: "Sign-in verification failure title")
        case .signInVerificationAlreadySignedIn:
            return NSLocalizedString(
                "signIn.verificationAlreadySignedIn.title",
                comment: "Already signed-in verification link title"
            )
        case .signInVerificationSessionChanged:
            return NSLocalizedString(
                "signIn.verificationSessionChanged.title",
                comment: "Changed-session verification link title"
            )
        case .activityPubRequiresSignIn:
            return NSLocalizedString(
                "activityPub.open.signInRequired.title",
                comment: "ActivityPub sign-in required title"
            )
        case .activityPubResolutionFailed:
            return NSLocalizedString(
                "activityPub.open.failed.title",
                comment: "ActivityPub resolution failed title"
            )
        case .activityPubNetworkError:
            return NSLocalizedString(
                "activityPub.open.networkError.title",
                comment: "ActivityPub network error title"
            )
        }
    }

    var message: String {
        switch self {
        case .signInVerificationFailed:
            return NSLocalizedString(
                "signIn.verificationFailed.message",
                comment: "Sign-in verification failure message"
            )
        case .signInVerificationAlreadySignedIn:
            return NSLocalizedString(
                "signIn.verificationAlreadySignedIn.message",
                comment: "Already signed-in verification link message"
            )
        case .signInVerificationSessionChanged:
            return NSLocalizedString(
                "signIn.verificationSessionChanged.message",
                comment: "Changed-session verification link message"
            )
        case .activityPubRequiresSignIn:
            return NSLocalizedString(
                "activityPub.open.signInRequired.message",
                comment: "ActivityPub sign-in required message"
            )
        case .activityPubResolutionFailed:
            return NSLocalizedString(
                "activityPub.open.failed.message",
                comment: "ActivityPub resolution failed message"
            )
        case .activityPubNetworkError:
            return NSLocalizedString(
                "activityPub.open.networkError.message",
                comment: "ActivityPub network error message"
            )
        }
    }
}

@MainActor
struct NavigationRootNoticePresentationAdapter {
    let coordinator: NavigationCoordinator

    var notice: NavigationRootError? {
        coordinator.rootError
    }

    var title: String {
        notice?.title ?? ""
    }

    var message: String {
        notice?.message ?? ""
    }

    var isPresented: Binding<Bool> {
        Binding(
            get: { coordinator.rootError != nil },
            set: { isPresented in
                if !isPresented {
                    coordinator.dismissRootError()
                }
            }
        )
    }

    func dismiss() {
        coordinator.dismissRootError()
    }
}

@Observable
@MainActor
class NavigationCoordinator {
    var paths: [AppTab: [NavigationDestination]] = [:]
    var currentTab: AppTab = .timeline
    private(set) var requestedSearch: SearchRequest?
    var rootError: NavigationRootError?
    private(set) var isResolvingActivityPubRoute = false
    private(set) var hasRequestedTab = false
    @ObservationIgnored private var postRouteGeneration: UInt64 = 0
    @ObservationIgnored private var activePostRouteTask: Task<Void, Never>?

    init() {
        #if DEBUG
            if UITestLaunchConfiguration.seedsRouterSearch {
                openSearch(query: UITestLaunchConfiguration.seededRouterSearchQuery)
            }
        #endif
    }

    var path: [NavigationDestination] {
        get { paths[currentTab] ?? [] }
        set { paths[currentTab] = newValue }
    }

    func pathBinding(for tab: AppTab) -> Binding<[NavigationDestination]> {
        Binding(
            get: { self.paths[tab] ?? [] },
            set: { self.paths[tab] = $0 }
        )
    }

    func navigateToProfile(handle: String) {
        append(.profile(handle: handle), to: currentTab)
    }

    func navigateToProfile(handle: String, on tab: AppTab) {
        append(.profile(handle: handle), to: tab, requested: true)
    }

    func navigateToPost(id: String) {
        append(.post(id: id), to: currentTab)
    }

    func navigateToPost(id: String, on tab: AppTab) {
        append(.post(id: id), to: tab, requested: true)
    }

    func navigateToNewsStory(id: String, on tab: AppTab = .news) {
        append(.newsStory(id: id), to: tab, requested: true)
    }

    func popToRoot() {
        path.removeAll()
    }

    func setCurrentTab(_ tab: AppTab, requested: Bool = false) {
        if requested {
            hasRequestedTab = true
        }
        currentTab = tab
    }

    func openSearch(query: String) {
        requestedSearch = SearchRequest(query: query)
        setCurrentTab(.search, requested: true)
    }

    func consumeRequestedSearch() -> SearchRequest? {
        defer { requestedSearch = nil }
        return requestedSearch
    }

    func consumeRequestedTab() {
        hasRequestedTab = false
    }

    func presentRootError(_ error: NavigationRootError) {
        rootError = error
    }

    func dismissRootError() {
        rootError = nil
    }

    func hasPath(for tab: AppTab) -> Bool {
        !(paths[tab]?.isEmpty ?? true)
    }

    func movePath(from source: AppTab, to destination: AppTab) {
        guard let sourcePath = paths[source], !sourcePath.isEmpty else {
            setCurrentTab(destination)
            return
        }
        var destinationPath = paths[destination] ?? []
        destinationPath.append(contentsOf: sourcePath)
        paths[destination] = destinationPath
        paths[source] = []
        setCurrentTab(destination)
    }

    func beginPostRoute() -> UInt64 {
        precondition(postRouteGeneration < UInt64.max, "Post route generation exhausted")
        activePostRouteTask?.cancel()
        activePostRouteTask = nil
        isResolvingActivityPubRoute = false
        postRouteGeneration += 1
        return postRouteGeneration
    }

    func cancelPostRoute() {
        activePostRouteTask?.cancel()
        activePostRouteTask = nil
        isResolvingActivityPubRoute = false
        postRouteGeneration &+= 1
    }

    func setResolvingActivityPubRoute(_ resolving: Bool, for generation: UInt64) {
        guard ownsPostRoute(generation) else { return }
        isResolvingActivityPubRoute = resolving
    }

    func cancelActivityPubResolution() {
        cancelPostRoute()
    }

    func ownsPostRoute(_ generation: UInt64) -> Bool {
        generation == postRouteGeneration
    }

    func retainPostRouteTask(_ task: Task<Void, Never>, for generation: UInt64) {
        guard ownsPostRoute(generation) else {
            task.cancel()
            return
        }
        activePostRouteTask = task
    }

    func finishPostRoute(_ generation: UInt64) {
        guard ownsPostRoute(generation) else { return }
        activePostRouteTask = nil
        isResolvingActivityPubRoute = false
    }

    private func append(_ destination: NavigationDestination, to tab: AppTab, requested: Bool = false) {
        setCurrentTab(tab, requested: requested)
        var tabPath = paths[tab] ?? []
        guard tabPath.last != destination else { return }
        tabPath.append(destination)
        paths[tab] = tabPath
    }
}
