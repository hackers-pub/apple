import SwiftUI

/// A navigation stack for a sheet that shows posts and profiles. Without it their
/// links would open in the window behind the sheet.
struct SheetNavigation<Content: View>: View {
    @ViewBuilder let content: () -> Content

    @State private var navigation = NavigationCoordinator()
    @State private var browser = ExternalURLRouter()
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthManager.self) private var authManager
    @Environment(NavigationCoordinator.self) private var windowNavigation

    /// The sheet has one stack, so its coordinator never leaves this tab.
    private static var tab: AppTab { .news }

    var body: some View {
        NavigationStack(path: navigation.pathBinding(for: Self.tab)) {
            content()
                .appNavigationDestinations()
        }
        .environment(navigation)
        .environment(browser)
        .environment(\.inAppLinkOpener, SceneLinkOpener(
            authManager: authManager,
            navigationCoordinator: navigation,
            externalURLRouter: browser
        ))
        .sheet(item: browserDestination) { destination in
            InAppBrowserSheetView(url: destination.url)
        }
        .onChange(of: navigation.currentTab, initial: true, stayOnTab)
        .onChange(of: navigation.requestedSearch, openSearchInWindow)
    }

    private var browserDestination: Binding<InAppBrowserDestination?> {
        Binding(
            get: { browser.destination },
            set: { destination in
                if destination == nil, let id = browser.destination?.id {
                    browser.dismissed(presentationID: id)
                }
            }
        )
    }

    private func stayOnTab() {
        navigation.setCurrentTab(Self.tab)
    }

    /// Search is a tab of the window, so a hashtag closes the sheet.
    private func openSearchInWindow() {
        guard let request = navigation.consumeRequestedSearch() else { return }
        dismiss()
        windowNavigation.openSearch(query: request.query)
    }
}
