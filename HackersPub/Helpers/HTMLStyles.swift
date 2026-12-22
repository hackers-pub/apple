import Foundation
import UIKit

enum HTMLStyles {
    private static let articleCSSTemplate = """
    html {
        color-scheme: light dark;
    }
    html, body {
        margin: 0;
        padding: 0;
    }
    body {
        font-family: {{fontFamily}};
        font-size: {{fontSize}}px;
        line-height: 1.35;
        padding: 4px 0 2px;
        color: light-dark(#000000, #ffffff);
        overflow-wrap: anywhere;
        word-break: break-word;
    }
    #content-root {
        display: block;
    }
    p:not([dir]), li:not([dir]), dt:not([dir]), dd:not([dir]), td:not([dir]), th:not([dir]),
    h1:not([dir]), h2:not([dir]), h3:not([dir]), h4:not([dir]), h5:not([dir]), h6:not([dir]) {
        unicode-bidi: plaintext;
        text-align: start;
    }
    img.custom-emoji {
        display: inline-block;
        width: auto;
        height: 1em;
        vertical-align: middle;
    }
    math[display="block"] {
        max-width: 100%;
        overflow-x: auto;
    }
    #content-root > :first-child { margin-top: 0 !important; }
    #content-root > :last-child { margin-bottom: 0 !important; }
    img, video {
        max-width: 100%;
        height: auto;
    }
    table {
        display: block;
        max-width: 100%;
        overflow-x: auto;
    }
    h1, h2, h3, h4, h5, h6 {
        margin-top: 0.5em;
        margin-bottom: 0.25em;
        font-weight: 600;
        color: light-dark(#000000, #ffffff);
    }
    h1 { font-size: 1.5em; }
    h2 { font-size: 1.3em; }
    h3 { font-size: 1.1em; }
    p { margin: 0.25em 0; }
    code {
        background-color: light-dark(rgba(128, 128, 128, 0.15), rgba(128, 128, 128, 0.3));
        padding: 2px 4px;
        border-radius: 3px;
        font-family: Menlo, Monaco, 'Courier New', monospace;
        font-size: 0.9em;
        color: light-dark(#000000, #ffffff);
    }
    pre {
        max-width: 100%;
        box-sizing: border-box;
        background-color: light-dark(rgba(128, 128, 128, 0.15), rgba(128, 128, 128, 0.3));
        padding: 8px;
        border-radius: 6px;
        overflow-x: auto;
        margin: 0.25em 0;
    }
    pre code {
        background-color: transparent;
        padding: 0;
    }
    blockquote {
        margin: 0.25em 0;
        padding-inline-start: 1em;
        border-inline-start: 3px solid light-dark(rgba(128, 128, 128, 0.3), rgba(128, 128, 128, 0.5));
        color: light-dark(rgba(0, 0, 0, 0.7), rgba(255, 255, 255, 0.7));
    }
    ul {
        margin: 0.25em 0;
        padding-inline-start: 1.5em;
    }
    ol {
        margin: 0.25em 0;
        padding-inline-start: 2.75em;
    }
    li {
        padding-inline-start: 0.15em;
    }
    li::marker {
        font-variant-numeric: tabular-nums;
    }
    a {
        color: light-dark(#007AFF, #0A84FF);
        text-decoration: none;
    }
    strong { font-weight: 600; }
    em { font-style: italic; }
    """

    private static let composePreviewCSSTemplate = """
    html {
        color-scheme: light dark;
    }
    html, body {
        margin: 0;
        padding: 0;
    }
    body {
        font-family: {{fontFamily}};
        font-size: {{fontSize}}px;
        line-height: 1.35;
        padding: 16px;
        color: light-dark(#000000, #ffffff);
        overflow-wrap: anywhere;
        word-break: break-word;
    }
    #content-root {
        display: block;
    }
    p:not([dir]), li:not([dir]), dt:not([dir]), dd:not([dir]), td:not([dir]), th:not([dir]),
    h1:not([dir]), h2:not([dir]), h3:not([dir]), h4:not([dir]), h5:not([dir]), h6:not([dir]) {
        unicode-bidi: plaintext;
        text-align: start;
    }
    img.custom-emoji {
        display: inline-block;
        width: auto;
        height: 1em;
        vertical-align: middle;
    }
    math[display="block"] {
        max-width: 100%;
        overflow-x: auto;
    }
    #content-root > :first-child { margin-top: 0 !important; }
    #content-root > :last-child { margin-bottom: 0 !important; }
    img, video {
        max-width: 100%;
        height: auto;
    }
    table {
        display: block;
        max-width: 100%;
        overflow-x: auto;
    }
    h1, h2, h3, h4, h5, h6 {
        margin-top: 1em;
        margin-bottom: 0.5em;
        font-weight: 600;
        color: light-dark(#000000, #ffffff);
    }
    h1 { font-size: 2em; }
    h2 { font-size: 1.5em; }
    h3 { font-size: 1.25em; }
    p { margin: 0.5em 0; }
    code {
        background-color: light-dark(rgba(128, 128, 128, 0.15), rgba(128, 128, 128, 0.3));
        padding: 2px 4px;
        border-radius: 3px;
        font-family: Menlo, Monaco, 'Courier New', monospace;
        font-size: 0.9em;
        color: light-dark(#000000, #ffffff);
    }
    pre {
        max-width: 100%;
        box-sizing: border-box;
        background-color: light-dark(rgba(128, 128, 128, 0.15), rgba(128, 128, 128, 0.3));
        padding: 12px;
        border-radius: 6px;
        overflow-x: auto;
    }
    pre code {
        background-color: transparent;
        padding: 0;
    }
    blockquote {
        margin: 0.5em 0;
        padding-inline-start: 1em;
        border-inline-start: 3px solid light-dark(rgba(128, 128, 128, 0.3), rgba(128, 128, 128, 0.5));
        color: light-dark(rgba(0, 0, 0, 0.7), rgba(255, 255, 255, 0.7));
    }
    ul {
        margin: 0.5em 0;
        padding-inline-start: 2em;
    }
    ol {
        margin: 0.5em 0;
        padding-inline-start: 2.75em;
    }
    li {
        padding-inline-start: 0.15em;
    }
    li::marker {
        font-variant-numeric: tabular-nums;
    }
    a {
        color: light-dark(#007AFF, #0A84FF);
        text-decoration: none;
    }
    strong { font-weight: 600; }
    em { font-style: italic; }
    """

    /// Generate CSS with dynamic font sizes based on user's text size preference.
    static func generateCSS(
        fontSize: CGFloat,
        fontFamily: String
    ) -> String {
        render(
            cssTemplate: articleCSSTemplate,
            fontSize: fontSize,
            fontFamily: fontFamily
        )
    }

    static func generateComposePreviewCSS(
        fontSize: CGFloat,
        fontFamily: String
    ) -> String {
        render(
            cssTemplate: composePreviewCSSTemplate,
            fontSize: fontSize,
            fontFamily: fontFamily
        )
    }

    private static func render(cssTemplate: String, fontSize: CGFloat, fontFamily: String) -> String {
        cssTemplate
            .replacingOccurrences(of: "{{fontSize}}", with: "\(fontSize)")
            .replacingOccurrences(of: "{{fontFamily}}", with: fontFamily)
    }

    /// Compose preview CSS using custom font settings
    @MainActor
    static var composePreviewCSS: String {
        let fontSettings = FontSettingsManager.shared
        let fontSize = fontSettings.scaledSize(for: .body)
        return generateComposePreviewCSS(fontSize: fontSize, fontFamily: fontSettings.cssFontFamily)
    }

    /// A second line of defense behind the sanitizer: a rendered document may
    /// show images and media, and nothing else. The app's own script is injected
    /// by WebKit and is not subject to this policy.
    static var contentSecurityPolicy: String {
        let origin = AppOrigin.current
        // A debug build that runs against a local server loads its images over HTTP.
        let localOrigin = origin == .production ? "" : " \(origin.baseURL.absoluteString)"
        let sources = "https: data:\(localOrigin)"
        return "default-src 'none'; img-src \(sources); media-src \(sources); "
            + "style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'"
    }

    static func wrapHTML(_ content: String, css: String) -> String {
        """
        <!DOCTYPE html>
        <html>
        <head>
            <meta charset="utf-8">
            <meta http-equiv="Content-Security-Policy" content="\(contentSecurityPolicy)">
            <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
            <style>\(css)</style>
        </head>
        <body>
            <div id="content-root" dir="auto">\(content)</div>
        </body>
        </html>
        """
    }
}
