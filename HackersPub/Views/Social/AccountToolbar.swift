import SwiftUI

/// The viewer's profile and Settings, in the same place on every root screen.
struct AccountToolbar: ToolbarContent {
    @Binding var showingSettings: Bool

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarLeading) {
            ViewerProfileButton()

            Button(
                NSLocalizedString("common.settings", comment: "Settings button"),
                systemImage: "gear",
                action: showSettings
            )
            .accessibilityIdentifier("toolbar.settings")
        }
    }

    private func showSettings() {
        showingSettings = true
    }
}
