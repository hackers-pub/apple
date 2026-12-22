@preconcurrency import Apollo
import SwiftUI

enum TabCustomizationScope: String {
    case guest
    case authenticated

    init(isAuthenticated: Bool) {
        self = isAuthenticated ? .authenticated : .guest
    }
}

struct TabCustomizationPersistenceContext: Equatable {
    let scope: TabCustomizationScope
    let epoch: UInt64
}

struct TabCustomizationPersistenceCoordinator<Value> {
    private(set) var activeContext: TabCustomizationPersistenceContext
    private(set) var value: Value
    private(set) var isRestoring = false

    var activeScope: TabCustomizationScope {
        activeContext.scope
    }

    init(scope: TabCustomizationScope, value: Value) {
        activeContext = TabCustomizationPersistenceContext(scope: scope, epoch: 1)
        self.value = value
    }

    @discardableResult
    mutating func transition(
        to scope: TabCustomizationScope,
        persist: (TabCustomizationPersistenceContext, Value) -> Void,
        restore: (TabCustomizationPersistenceContext) -> Value
    ) -> TabCustomizationPersistenceContext {
        let previousContext = activeContext
        precondition(previousContext.epoch < UInt64.max, "Tab customization epoch exhausted")
        let nextContext = TabCustomizationPersistenceContext(
            scope: scope,
            epoch: previousContext.epoch + 1
        )

        guard previousContext.scope != scope else {
            activeContext = nextContext
            return nextContext
        }

        guard activeContext == previousContext else { return activeContext }
        persist(previousContext, value)
        activeContext = nextContext
        isRestoring = true
        guard activeContext == nextContext else { return activeContext }
        let restoredValue = restore(nextContext)
        guard activeContext == nextContext else { return activeContext }
        value = restoredValue
        isRestoring = false
        return nextContext
    }

    @discardableResult
    mutating func apply(
        _ value: Value,
        from context: TabCustomizationPersistenceContext,
        persist: (TabCustomizationPersistenceContext, Value) -> Void
    ) -> Bool {
        guard !isRestoring, context == activeContext else { return false }

        self.value = value
        persist(context, value)
        return true
    }
}

struct TabCustomizationPersistenceAdapter<Value> {
    private var coordinator: TabCustomizationPersistenceCoordinator<Value>
    private let persist: (TabCustomizationPersistenceContext, Value) -> Void
    private let restore: (TabCustomizationPersistenceContext) -> Value

    init(
        scope: TabCustomizationScope,
        value: Value,
        persist: @escaping (TabCustomizationPersistenceContext, Value) -> Void,
        restore: @escaping (TabCustomizationPersistenceContext) -> Value
    ) {
        coordinator = TabCustomizationPersistenceCoordinator(scope: scope, value: value)
        self.persist = persist
        self.restore = restore
    }

    var activeScope: TabCustomizationScope {
        coordinator.activeScope
    }

    var activeContext: TabCustomizationPersistenceContext {
        coordinator.activeContext
    }

    var value: Value {
        coordinator.value
    }

    @discardableResult
    mutating func transition(to scope: TabCustomizationScope) -> TabCustomizationPersistenceContext {
        coordinator.transition(to: scope, persist: persist, restore: restore)
    }

    @discardableResult
    mutating func apply(
        _ value: Value,
        from context: TabCustomizationPersistenceContext
    ) -> Bool {
        coordinator.apply(value, from: context, persist: persist)
    }
}

enum TabCustomizationStorage {
    private static let baseStorageKey = "tabViewCustomization"

    static func load(for scope: TabCustomizationScope) -> TabViewCustomization {
        guard
            let data = UserDefaults.standard.data(forKey: storageKey(for: scope)),
            let customization = try? JSONDecoder().decode(TabViewCustomization.self, from: data)
        else {
            return TabViewCustomization()
        }

        return customization
    }

    static func save(_ customization: TabViewCustomization, for scope: TabCustomizationScope) {
        guard let data = try? JSONEncoder().encode(customization) else { return }
        UserDefaults.standard.set(data, forKey: storageKey(for: scope))
    }

    private static func storageKey(for scope: TabCustomizationScope) -> String {
        "\(baseStorageKey).\(scope.rawValue)"
    }
}

@MainActor
struct ContentViewSearchRequestConsumer {
    let navigationCoordinator: NavigationCoordinator

    @discardableResult
    func consume(forward: (SearchRequest) -> Void) -> SearchRequest? {
        guard let request = navigationCoordinator.consumeRequestedSearch() else { return nil }
        forward(request)
        return request
    }

    @discardableResult
    func consume(_ apply: (String) -> Void) -> SearchRequest? {
        consume(forward: { apply($0.query) })
    }
}

enum NotificationsListVisibilityPolicy {
    static func isListVisible(
        isAuthenticated: Bool,
        selectedTab: AppTab,
        hasNotificationsPath: Bool,
        isCompanionPresented: Bool
    ) -> Bool {
        guard isAuthenticated else { return false }
        if selectedTab == .notifications {
            return !hasNotificationsPath
        }
        return isCompanionPresented
    }
}

// swiftlint:disable:next type_body_length
struct ContentView: View {
    private static let companionRequestedKey = "layout.notificationsCompanionRequested"

    @State private var searchText = ""
    @State private var searchSubmitRequest: SearchSubmitRequest?
    @State private var routerSearchRequest: SearchRequest?
    @State private var searchSubmitGeneration = 0
    @Environment(AuthManager.self) private var authManager
    @Environment(SceneState.self) private var sceneState
    @Environment(NavigationCoordinator.self) private var navigationCoordinator
    @Environment(NotificationReadState.self) private var notificationReadState
    @Environment(ExternalURLRouter.self) private var externalURLRouter
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var tabCustomizationPersistence = TabCustomizationPersistenceAdapter(
        scope: .guest,
        value: TabCustomizationStorage.load(for: .guest),
        persist: { context, customization in
            TabCustomizationStorage.save(customization, for: context.scope)
        },
        restore: { context in
            TabCustomizationStorage.load(for: context.scope)
        }
    )
    @State private var selectedTab: AppTab = .timeline
    @State private var showingComposeView = false
    @State private var notificationFeedController = NotificationFeedController()
    @State private var containerWidth: CGFloat = 0
    /// Each window has its own companion column. A new window starts with the last choice.
    @State private var isNotificationsCompanionRequested = UserDefaults.standard.bool(
        forKey: Self.companionRequestedKey
    )
    @State private var isNotificationsCompanionPresented = false
    @State private var pushCoordinator = PushNotificationCoordinator.shared

    var body: some View {
        Group {
            if authManager.isLoading {
                ProgressView(NSLocalizedString("timeline.loading", comment: "Loading indicator"))
            } else {
                mainContent
            }
        }
        .sheet(isPresented: $showingComposeView) {
            ComposeView()
        }
        .alert(
            rootNoticePresentation.title,
            isPresented: rootNoticePresentation.isPresented
        ) {
            rootNoticeAlertActions
        } message: {
            Text(rootNoticePresentation.message)
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            containerWidth = width
        }
        .onChange(of: pushCoordinator.pendingPayload, initial: true) { _, _ in
            dispatchPendingPushRoute()
        }
        .onChange(of: authManager.isLoading) { _, _ in
            dispatchPendingPushRoute()
        }
        .onChange(of: authManager.accountIdentity?.id) { _, _ in
            dispatchPendingPushRoute()
        }
        .onChange(of: sceneState.id) { _, _ in
            dispatchPendingPushRoute()
        }
    }

    private var mainContent: some View {
        TabView(selection: $selectedTab) {
            if authManager.isAuthenticated {
                TabSection(NSLocalizedString("tab.section.home", comment: "Home tabs section")) {
                    Tab(
                        NSLocalizedString("tab.timeline", comment: "Timeline tab"),
                        systemImage: "house",
                        value: AppTab.timeline,
                        role: nil
                    ) {
                        PersonalTimelineView(showingComposeView: $showingComposeView)
                            .activityPubResolutionBanner()
                    }
                    .customizationID("timeline")
                    .customizationBehavior(.disabled, for: .tabBar)
                    .tabPlacement(.pinned)

                    Tab(
                        NSLocalizedString("tab.notifications", comment: "Notifications tab"),
                        systemImage: "bell",
                        value: AppTab.notifications,
                        role: nil
                    ) {
                        NotificationsView(
                            controller: notificationFeedController,
                            presentation: .primary,
                            isOnScreen: isNotificationsOnScreen
                        )
                        .activityPubResolutionBanner()
                    }
                    .customizationID("notifications")
                    .tabPlacement(.pinned)
                    .badge(notificationReadState.presentation.badgeCount)
                }
                .customizationID("section.authenticated.home")
                .tabPlacement(.sidebarOnly)

                TabSection(NSLocalizedString("tab.section.discover", comment: "Discover tabs section")) {
                    Tab(
                        NSLocalizedString("tab.news", comment: "News tab"),
                        systemImage: "newspaper",
                        value: AppTab.news,
                        role: nil
                    ) {
                        NewsView()
                            .activityPubResolutionBanner()
                    }
                    .customizationID("news")
                    .tabPlacement(.pinned)

                    Tab(
                        NSLocalizedString("tab.explore", comment: "Explore tab"),
                        systemImage: "globe",
                        value: AppTab.explore,
                        role: nil
                    ) {
                        ExploreView(showingComposeView: $showingComposeView)
                            .activityPubResolutionBanner()
                    }
                    .customizationID("explore")
                    .tabPlacement(.pinned)
                }
                .customizationID("section.authenticated.discover")
                .tabPlacement(.sidebarOnly)

                if showsBookmarksTab {
                    TabSection(NSLocalizedString("tab.section.library", comment: "Library tabs section")) {
                        Tab(
                            NSLocalizedString("tab.bookmarks", comment: "Bookmarks tab"),
                            systemImage: "bookmark",
                            value: AppTab.bookmarks,
                            role: nil
                        ) {
                            NavigationStack(path: navigationCoordinator.pathBinding(for: .bookmarks)) {
                                BookmarksView(showingComposeView: $showingComposeView)
                                    .appNavigationDestinations()
                            }
                            .activityPubResolutionBanner()
                        }
                        .customizationID("bookmarks")
                        .defaultVisibility(.visible, for: .tabBar)
                        .tabPlacement(.pinned)
                    }
                    .customizationID("section.authenticated.library")
                    .tabPlacement(.sidebarOnly)
                }

                Tab(
                    NSLocalizedString("tab.search", comment: "Search tab"),
                    systemImage: "magnifyingglass",
                    value: AppTab.search,
                    role: .search
                ) {
                    SearchView(
                        searchText: $searchText,
                        showingComposeView: $showingComposeView,
                        searchSubmitRequest: searchSubmitRequest,
                        routerSearchRequest: routerSearchRequest,
                        onRouterSearchRequestHandled: acknowledgeRouterSearchRequest
                    )
                    .searchable(text: $searchText)
                    .onSubmit(of: .search) {
                        submitSearch(query: searchText)
                    }
                    .textInputAutocapitalization(.never)
                    .activityPubResolutionBanner()
                }
                .accessibilityIdentifier("tab.search")
                .customizationID("search")
            } else {
                TabSection(NSLocalizedString("tab.section.browse", comment: "Browse tabs section")) {
                    Tab(
                        NSLocalizedString("tab.local", comment: "Local tab"),
                        systemImage: "cat",
                        value: AppTab.local,
                        role: nil
                    ) {
                        LocalTimelineView()
                            .activityPubResolutionBanner()
                    }
                    .customizationID("local")
                    .customizationBehavior(.disabled, for: .tabBar)
                    .tabPlacement(.pinned)

                    Tab(
                        NSLocalizedString("tab.fediverse", comment: "Fediverse tab"),
                        systemImage: "globe",
                        value: AppTab.global,
                        role: nil
                    ) {
                        TimelineView()
                            .activityPubResolutionBanner()
                    }
                    .customizationID("global")
                    .tabPlacement(.pinned)

                    Tab(
                        NSLocalizedString("tab.news", comment: "News tab"),
                        systemImage: "newspaper",
                        value: AppTab.news,
                        role: nil
                    ) {
                        NewsView()
                            .activityPubResolutionBanner()
                    }
                    .customizationID("news")
                    .tabPlacement(.pinned)
                }
                .customizationID("section.guest.browse")
                .tabPlacement(.sidebarOnly)

                Tab(
                    NSLocalizedString("tab.search", comment: "Search tab"),
                    systemImage: "magnifyingglass",
                    value: AppTab.search,
                    role: .search
                ) {
                    SearchView(
                        searchText: $searchText,
                        searchSubmitRequest: searchSubmitRequest,
                        routerSearchRequest: routerSearchRequest,
                        onRouterSearchRequestHandled: acknowledgeRouterSearchRequest
                    )
                    .searchable(text: $searchText)
                    .onSubmit(of: .search) {
                        submitSearch(query: searchText)
                    }
                    .textInputAutocapitalization(.never)
                    .activityPubResolutionBanner()
                }
                .accessibilityIdentifier("tab.search")
                .customizationID("search")

                TabSection(NSLocalizedString("tab.section.account", comment: "Account tabs section")) {
                    Tab(
                        NSLocalizedString("tab.signIn", comment: "Sign in tab"),
                        systemImage: "rectangle.portrait.and.arrow.right",
                        value: AppTab.signIn,
                        role: nil
                    ) {
                        SignInView()
                            .activityPubResolutionBanner()
                    }
                    .accessibilityIdentifier("tab.sign-in")
                    .customizationID("signIn")
                    .tabPlacement(.pinned)
                }
                .customizationID("section.guest.account")
                .tabPlacement(.sidebarOnly)
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tabViewCustomization(tabViewCustomizationBinding(for: tabCustomizationPersistence.activeContext))
        .environment(\.feedMaximumWidth, adaptiveLayoutPolicy.feedMaximumWidth)
        .environment(
            \.companionToolbarConfiguration,
            companionToolbarConfiguration
        )
        .inspector(isPresented: notificationsCompanionBinding) {
            NotificationsView(
                controller: notificationFeedController,
                presentation: .companion(
                    close: closeNotificationsCompanion,
                    openPrimary: openPrimaryNotifications
                ),
                isOnScreen: isNotificationsOnScreen
            )
            .inspectorColumnWidth(min: 320, ideal: 380, max: 420)
        }
        .task {
            synchronizeTabCustomizationScope(isAuthenticated: authManager.isAuthenticated)
            // Set default tab based on auth state
            if !applyRequestedTabIfAvailable(isAuthenticated: authManager.isAuthenticated) {
                selectedTab = AppTabSelectionPolicy.defaultTab(isAuthenticated: authManager.isAuthenticated)
                updateCurrentTab()
            }
            forwardRequestedSearch()
        }
        .task(id: notificationReadSession) {
            await pushCoordinator.sessionDidChange(notificationReadSession)
            await refreshNotificationBadge()
        }
        .task {
            installPushNotificationHooks()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task {
                await pushCoordinator.appDidBecomeActive()
                await refreshNotificationBadge()
            }
        }
        .onChange(of: notificationReadState.unreadCount) { _, count in
            guard let count else { return }
            pushCoordinator.updateBadge(count)
        }
        .onChange(of: isNotificationsOnScreen, initial: true) { _, visible in
            sceneState.isNotificationsListVisible = visible
        }
        .onChange(of: authManager.isAuthenticated) { _, isAuth in
            synchronizeTabCustomizationScope(isAuthenticated: isAuth)
            if !isAuth {
                showingComposeView = false
                searchText = ""
                searchSubmitRequest = nil
                routerSearchRequest = nil
                Task {
                    await notificationFeedController.load(for: nil, readState: notificationReadState)
                }
            }
            // Switch to appropriate tab when auth state changes
            if applyRequestedTabIfAvailable(isAuthenticated: isAuth) {
                return
            } else if migrateDeepLinkPathIfNeeded(isAuthenticated: isAuth) {
                return
            } else {
                selectedTab = AppTabSelectionPolicy.defaultTab(isAuthenticated: isAuth)
                updateCurrentTab()
            }
        }
        .onChange(of: selectedTab) { _, _ in
            updateCurrentTab()
        }
        .onChange(of: navigationCoordinator.currentTab) { _, tab in
            let normalizedTab = AppTabSelectionPolicy.normalized(
                tab,
                isAuthenticated: authManager.isAuthenticated
            )
            guard normalizedTab == tab else {
                navigationCoordinator.setCurrentTab(normalizedTab)
                return
            }
            guard selectedTab != normalizedTab else { return }
            selectedTab = normalizedTab
        }
        .onChange(of: navigationCoordinator.requestedSearch) { _, _ in
            forwardRequestedSearch()
        }
        .onChange(of: showsBookmarksTab) { _, isShown in
            if !isShown {
                navigationCoordinator.leaveBookmarksTab()
            }
        }
        .onChange(
            of: adaptiveLayoutPolicy.shouldPresentNotificationsCompanion,
            initial: true
        ) { _, shouldPresent in
            isNotificationsCompanionPresented = shouldPresent
        }
    }

    /// A tab bar has room for five tabs. The system would move the others behind More, where the
    /// navigation of a tab does not work. Without the tab, the viewer's profile opens the bookmarks.
    private var showsBookmarksTab: Bool {
        UIDevice.current.userInterfaceIdiom != .phone && horizontalSizeClass != .compact
    }

    private var selectedAppTab: AppTab {
        AppTabSelectionPolicy.normalized(
            selectedTab,
            isAuthenticated: authManager.isAuthenticated
        )
    }

    private var adaptiveLayoutPolicy: AdaptiveAppLayoutPolicy {
        AdaptiveAppLayoutPolicy(
            horizontalSizeClass: horizontalSizeClass,
            containerWidth: containerWidth,
            isAuthenticated: authManager.isAuthenticated,
            selectedTab: selectedAppTab,
            isNotificationsCompanionRequested: isNotificationsCompanionRequested
        )
    }

    private var notificationsCompanionBinding: Binding<Bool> {
        Binding(
            get: { isNotificationsCompanionPresented },
            set: { isPresented in
                guard isPresented || !adaptiveLayoutPolicy.shouldPresentNotificationsCompanion else { return }
                isNotificationsCompanionPresented = isPresented
            }
        )
    }

    private var companionToolbarConfiguration: CompanionToolbarConfiguration {
        CompanionToolbarConfiguration(
            isAvailable: adaptiveLayoutPolicy.canOfferNotificationsCompanion
                && selectedAppTab != .notifications
                && !isNotificationsCompanionPresented,
            show: showNotificationsCompanion
        )
    }

    private func showNotificationsCompanion() {
        setNotificationsCompanionRequested(true)
        isNotificationsCompanionPresented = true
    }

    private func closeNotificationsCompanion() {
        setNotificationsCompanionRequested(false)
        isNotificationsCompanionPresented = false
    }

    private func setNotificationsCompanionRequested(_ requested: Bool) {
        isNotificationsCompanionRequested = requested
        UserDefaults.standard.set(requested, forKey: Self.companionRequestedKey)
    }

    private func openPrimaryNotifications() {
        navigationCoordinator.setCurrentTab(.notifications)
    }

    private func updateCurrentTab() {
        let tab = selectedAppTab
        guard navigationCoordinator.currentTab != tab else { return }
        navigationCoordinator.setCurrentTab(tab)
    }

    private var rootNoticePresentation: NavigationRootNoticePresentationAdapter {
        NavigationRootNoticePresentationAdapter(coordinator: navigationCoordinator)
    }

    @ViewBuilder
    private var rootNoticeAlertActions: some View {
        switch rootNoticePresentation.notice {
        case .activityPubRequiresSignIn:
            Button(NSLocalizedString("tab.signIn", comment: "Sign in button")) {
                rootNoticePresentation.dismiss()
                navigationCoordinator.setCurrentTab(.signIn, requested: true)
            }
            Button(NSLocalizedString("common.cancel", comment: "Cancel button"), role: .cancel) {
                rootNoticePresentation.dismiss()
            }
        case let .activityPubResolutionFailed(urlString):
            if let url = URL(string: urlString) {
                Button(
                    NSLocalizedString(
                        "activityPub.open.openInAppBrowser",
                        comment: "Open in in-app browser button"
                    )
                ) {
                    rootNoticePresentation.dismiss()
                    externalURLRouter.openInApp(url)
                }
            }
            Button(NSLocalizedString("compose.error.ok", comment: "OK button"), role: .cancel) {
                rootNoticePresentation.dismiss()
            }
        case let .activityPubNetworkError(pageURL, activityPubURL):
            Button(NSLocalizedString("common.retry", comment: "Retry button")) {
                rootNoticePresentation.dismiss()
                DeepLinkNavigator.open(
                    .activityPubObject(pageURL: pageURL, activityPubURL: activityPubURL),
                    authManager: authManager,
                    navigationCoordinator: navigationCoordinator,
                    externalURLRouter: externalURLRouter
                )
            }
            Button(NSLocalizedString("common.cancel", comment: "Cancel button"), role: .cancel) {
                rootNoticePresentation.dismiss()
            }
        case let .signInVerificationUnrequested(token, code):
            Button(NSLocalizedString("tab.signIn", comment: "Sign in button")) {
                rootNoticePresentation.dismiss()
                DeepLinkNavigator.completeSignIn(
                    token: token,
                    code: code,
                    authManager: authManager,
                    navigationCoordinator: navigationCoordinator
                )
            }
            Button(NSLocalizedString("common.cancel", comment: "Cancel button"), role: .cancel) {
                rootNoticePresentation.dismiss()
            }
        case .signInVerificationFailed, .signInVerificationAlreadySignedIn, .signInVerificationSessionChanged,
             .accountDeleted, nil:
            Button(NSLocalizedString("compose.error.ok", comment: "OK button"), role: .cancel) {
                rootNoticePresentation.dismiss()
            }
        }
    }

    private var notificationReadSession: NotificationReadSession? {
        currentNotificationReadSession(for: authManager)
    }

    private func refreshNotificationBadge() async {
        let session = notificationReadSession
        await notificationReadState.refreshUnreadCount(for: session)
        // Re-apply even an unchanged count: a delivered push may have set a stale icon badge.
        guard session != nil, session == notificationReadSession,
              let count = notificationReadState.unreadCount
        else {
            return
        }
        pushCoordinator.updateBadge(count)
    }

    /// The notifications list is on screen as the selected tab or the iPad companion column.
    private var isNotificationsOnScreen: Bool {
        NotificationsListVisibilityPolicy.isListVisible(
            isAuthenticated: authManager.isAuthenticated,
            selectedTab: selectedAppTab,
            hasNotificationsPath: navigationCoordinator.hasPath(for: .notifications),
            isCompanionPresented: isNotificationsCompanionPresented
        )
    }

    private func installPushNotificationHooks() {
        let readState = notificationReadState
        let authManager = authManager
        pushCoordinator.currentAccountNodeID = {
            authManager.isAuthenticated ? authManager.accountIdentity?.id : nil
        }
        pushCoordinator.onForegroundNotification = {
            Task { @MainActor in
                await readState.refreshUnreadCount(for: currentNotificationReadSession(for: authManager))
            }
        }
        pushCoordinator.isNotificationsVisible = { SceneDirectory.shared.isNotificationsListVisible }
        let pushCoordinator = pushCoordinator
        readState.beginMarkedRead = {
            let deliveredIDs = await pushCoordinator.snapshotDeliveredNotificationIdentifiers()
            return { unreadCount in
                // Only an all-read result clears notifications already present before the check;
                // pushes delivered afterwards stay in Notification Center.
                guard unreadCount == 0 else { return }
                pushCoordinator.clearDeliveredNotifications(identifiers: deliveredIDs)
            }
        }
    }

    private func dispatchPendingPushRoute() {
        guard let sceneID = sceneState.id else { return }
        pushCoordinator.dispatchPendingRoute(
            authManager: authManager,
            sceneID: sceneID,
            navigationCoordinator: navigationCoordinator
        )
    }

    private func forwardRequestedSearch() {
        ContentViewSearchRequestConsumer(navigationCoordinator: navigationCoordinator).consume(
            forward: { routerSearchRequest = $0 }
        )
    }

    private func acknowledgeRouterSearchRequest(_ request: SearchRequest) {
        guard routerSearchRequest?.id == request.id else { return }
        routerSearchRequest = nil
    }

    private func tabViewCustomizationBinding(
        for context: TabCustomizationPersistenceContext
    ) -> Binding<TabViewCustomization> {
        let capturedValue = tabCustomizationPersistence.value
        return Binding(
            get: {
                guard tabCustomizationPersistence.activeContext == context else {
                    return capturedValue
                }
                return tabCustomizationPersistence.value
            },
            set: { customization in
                tabCustomizationPersistence.apply(customization, from: context)
            }
        )
    }

    private func synchronizeTabCustomizationScope(isAuthenticated: Bool) {
        tabCustomizationPersistence.transition(
            to: TabCustomizationScope(isAuthenticated: isAuthenticated)
        )
    }

    private func submitSearch(query: String) {
        searchSubmitGeneration &+= 1
        searchSubmitRequest = SearchSubmitRequest(id: searchSubmitGeneration, query: query)
    }

    @discardableResult
    private func applyRequestedTabIfAvailable(isAuthenticated: Bool) -> Bool {
        guard navigationCoordinator.hasRequestedTab else { return false }

        let requestedTab = navigationCoordinator.currentTab
        navigationCoordinator.consumeRequestedTab()

        guard AppTabSelectionPolicy.isSelectable(requestedTab, isAuthenticated: isAuthenticated) else {
            return false
        }

        selectedTab = requestedTab
        return true
    }

    private func migrateDeepLinkPathIfNeeded(isAuthenticated: Bool) -> Bool {
        if isAuthenticated, navigationCoordinator.hasPath(for: .local) {
            navigationCoordinator.movePath(from: .local, to: .timeline)
            selectedTab = .timeline
            return true
        }

        if !isAuthenticated, navigationCoordinator.hasPath(for: .timeline) {
            navigationCoordinator.movePath(from: .timeline, to: .local)
            selectedTab = .local
            return true
        }

        return false
    }
}

private struct ActivityPubResolutionBannerModifier: ViewModifier {
    @Environment(NavigationCoordinator.self) private var navigationCoordinator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if navigationCoordinator.isResolvingActivityPubRoute {
                    ActivityPubResolutionBanner(onCancel: navigationCoordinator.cancelActivityPubResolution)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(
                reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.25),
                value: navigationCoordinator.isResolvingActivityPubRoute
            )
        }
    }
}

private extension View {
    /// Shows the "opening page" banner above the tab bar, wherever the tab bar is.
    func activityPubResolutionBanner() -> some View {
        modifier(ActivityPubResolutionBannerModifier())
    }
}

private struct ActivityPubResolutionBanner: View {
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
                .controlSize(.small)

            Text(
                NSLocalizedString(
                    "link.opening",
                    comment: "Shown while a link is being opened"
                )
            )
            .font(.subheadline)

            Spacer(minLength: 4)

            Button(NSLocalizedString("common.cancel", comment: "Cancel button"), action: onCancel)
                .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("activityPub.resolution.banner")
    }
}

#Preview {
    @Previewable @State var scene = SceneState()
    ContentView()
        .environment(AuthManager.shared)
        .environment(NotificationReadState())
        .environment(scene)
        .environment(scene.navigation)
        .environment(scene.externalURLRouter)
        .environmentObject(FontSettingsManager.shared)
    // swiftlint:disable:next file_length
}
