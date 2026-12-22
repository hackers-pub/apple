import Foundation
@testable import HackersPub
import Testing
import WebKit

@MainActor
struct HTMLContentSecurityPolicyTests {
    /// Content JavaScript is on here, unlike in the app, so that only the policy
    /// can stop the script.
    @Test(arguments: [(true, false), (false, true)])
    func policyStopsAScriptThatReachesTheDocument(hasPolicy: Bool, runs: Bool) async throws {
        var html = HTMLStyles.wrapHTML("<p>x</p><script>window.didRun = true</script>", css: "p { color: red; }")
        if !hasPolicy {
            html = html.replacingOccurrences(of: HTMLStyles.contentSecurityPolicy, with: "")
        }
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        webView.loadHTMLString(html, baseURL: nil)
        try await waitForRenderer(attempts: 500) {
            let ready = try? await webView.evaluateJavaScript(
                "document.readyState === 'complete' && document.querySelector('p') !== null"
            ) as? Bool
            return ready == true
        }

        let didRun = try await webView.evaluateJavaScript("window.didRun === true") as? Bool
        #expect(didRun == runs)
        let color = try await webView.evaluateJavaScript("getComputedStyle(document.querySelector('p')).color") as? String
        #expect(color == "rgb(255, 0, 0)")
    }

    @Test
    func localServerImagesAreAllowedOnlyDuringAnOverride() throws {
        #expect(!HTMLStyles.contentSecurityPolicy.contains("http:"))
        #expect(HTMLStyles.contentSecurityPolicy.contains("img-src https: data:;"))
        let override = try #require(
            try E2ELaunchConfiguration.override(arguments: ["app", "-HPOriginOverride", "http://localhost:18620"])
        )
        E2ELaunchConfiguration.$scopedOverride.withValue(override) {
            #expect(HTMLStyles.contentSecurityPolicy.contains("img-src https: data: http://localhost:18620;"))
        }
    }
}
