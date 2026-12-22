import WebKit

/// Shared WebKit hardening for every app-owned HTML document.
@MainActor
enum HTMLWebSecurityConfiguration {
    static func make() -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        #if DEBUG
            E2EWebContentBlocker.shared.install(in: configuration)
        #endif
        return configuration
    }
}
