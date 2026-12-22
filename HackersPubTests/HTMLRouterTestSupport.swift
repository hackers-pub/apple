import Foundation
@testable import HackersPub

/// Records every URL the router hands to the operating system so tests can
/// prove that a disallowed link never escapes the app.
@MainActor
final class HTMLTestRecordingSystemURLOpener {
    private(set) var openedURLs: [URL] = []

    func open(_ url: URL) {
        openedURLs.append(url)
    }

    func makeRouter() -> ExternalURLRouter {
        ExternalURLRouter(systemOpener: { [self] url in open(url) })
    }
}

/// Captures the persisted in-app browser preference so a test that changes it
/// can restore the original value (including "unset") afterwards.
@MainActor
struct HTMLTestInAppBrowserPreference {
    private let originalValue: Any?

    init() {
        originalValue = UserDefaults.standard.object(forKey: ExternalURLRouter.useInAppBrowserKey)
    }

    func restore() {
        if let originalValue {
            UserDefaults.standard.set(originalValue, forKey: ExternalURLRouter.useInAppBrowserKey)
        } else {
            UserDefaults.standard.removeObject(forKey: ExternalURLRouter.useInAppBrowserKey)
        }
    }
}
