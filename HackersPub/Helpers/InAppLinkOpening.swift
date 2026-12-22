import Foundation
import SwiftUI

enum InAppLinkResult: Equatable, Sendable {
    /// Shown by a screen of this app.
    case openedInApp
    /// Handed to a browser, inside the app or outside.
    case openedInBrowser
    /// Not opened, because the link is unsafe or no app can open it.
    case rejected
}

/// Opens links that people tap in content. Each scene provides its own.
@MainActor
protocol InAppLinkOpening {
    func open(_ url: URL) async -> InAppLinkResult
}

extension EnvironmentValues {
    @Entry var inAppLinkOpener: (any InAppLinkOpening)?
}
