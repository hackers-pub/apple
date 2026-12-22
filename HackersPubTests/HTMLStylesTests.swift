@testable import HackersPub
import Testing
import UIKit
import WebKit

@MainActor
struct HTMLStylesTests {
    enum Stylesheet: CaseIterable {
        case content
        case composePreview

        var css: String {
            switch self {
            case .content:
                HTMLStyles.generateCSS(fontSize: 17, fontFamily: "-apple-system")
            case .composePreview:
                HTMLStyles.generateComposePreviewCSS(fontSize: 17, fontFamily: "-apple-system")
            }
        }
    }

    @Test(arguments: Stylesheet.allCases)
    func wideContentStaysInsideThePageAndScrollsOnItsOwn(_ stylesheet: Stylesheet) async throws {
        let page = try StyledPage(stylesheet.css, style: .light)
        defer { page.close() }
        try await page.waitForLoad()

        #expect(try await page.bool("document.documentElement.scrollWidth <= 320"))
        #expect(try await page.bool("rect('img').width <= rect('#content-root').width + 1"))
        // The attributes say 1000 pixels high; the height must follow the width.
        #expect(try await page.bool("Math.abs(rect('img').height - rect('img').width / 2) < 1"))
        for selector in ["table", "pre"] {
            #expect(
                try await page.bool("rect('\(selector)').width <= rect('#content-root').width + 1"),
                "\(selector)"
            )
            #expect(
                try await page.bool(
                    "document.querySelector('\(selector)').scrollWidth > document.querySelector('\(selector)').clientWidth"
                ),
                "\(selector)"
            )
        }
    }

    @Test(arguments: Stylesheet.allCases, [
        (UIUserInterfaceStyle.light, "rgb(0, 0, 0)", "rgb(0, 122, 255)"),
        (UIUserInterfaceStyle.dark, "rgb(255, 255, 255)", "rgb(10, 132, 255)")
    ])
    func colorsFollowTheInterfaceStyle(
        _ stylesheet: Stylesheet,
        expected: (style: UIUserInterfaceStyle, text: String, link: String)
    ) async throws {
        let page = try StyledPage(stylesheet.css, style: expected.style)
        defer { page.close() }
        try await page.waitForLoad()

        #expect(try await page.bool("getComputedStyle(document.body).color === '\(expected.text)'"))
        #expect(
            try await page.bool("getComputedStyle(document.querySelector('a')).color === '\(expected.link)'")
        )
    }
}

@MainActor
private final class StyledPage {
    private struct LoadTimeout: Error {}

    private let window: UIWindow
    private let webView: WKWebView

    init(_ css: String, style: UIUserInterfaceStyle) throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        window = UIWindow(windowScene: scene)
        window.frame = frame
        window.overrideUserInterfaceStyle = style
        webView = WKWebView(frame: frame, configuration: HTMLWebSecurityConfiguration.make())
        window.addSubview(webView)
        window.isHidden = false

        let image = "data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='2000' height='1000'/%3E"
        let content = """
        <p><a href="https://example.com">link</a></p>
        <img src="\(image)" width="2000" height="1000">
        <table><tr><td><div style="width: 900px">wide</div></td></tr></table>
        <pre><code>\(String(repeating: "wide ", count: 200))</code></pre>
        """
        webView.loadHTMLString(HTMLStyles.wrapHTML(content, css: css), baseURL: nil)
    }

    func waitForLoad() async throws {
        for _ in 0 ..< 500 {
            if try await bool("document.readyState === 'complete' && document.querySelector('pre') !== null") {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw LoadTimeout()
    }

    func bool(_ expression: String) async throws -> Bool {
        let source = """
        (function() {
            function rect(selector) { return document.querySelector(selector).getBoundingClientRect(); }
            return Boolean(\(expression));
        })()
        """
        let result = try await webView.evaluateJavaScript(source)
        return try #require(result as? Bool)
    }

    func close() {
        webView.stopLoading()
        window.isHidden = true
    }
}
