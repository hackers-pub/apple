@testable import HackersPub
import Testing
import UIKit

struct HTMLReadMoreRendererTests {
    @Test
    @MainActor
    func readMoreRetainsSemanticEmphasisAfterBodyStyling() async throws {
        let bodyColor = UIColor(red: 0.18, green: 0.42, blue: 0.27, alpha: 1)
        let html = #"<p><span style="color: red">Body text that is truncated</span></p>"#
            .htmlTruncated(
                limit: 4,
                options: HTMLTruncateOptions(readMoreText: "Read more")
            )

        let rendered = try await HTMLTextRenderer.attributedString(
            cacheKey: UUID().uuidString,
            html: html,
            uiFont: .preferredFont(forTextStyle: .body),
            uiColor: bodyColor,
            allowsReadMoreMarkers: true
        )
        let renderedText = rendered.string as NSString
        let bodyRange = renderedText.range(of: "Body")
        let readMoreRange = renderedText.range(of: "Read more")

        #expect(bodyRange.location != NSNotFound)
        #expect(readMoreRange.location != NSNotFound)
        guard bodyRange.location != NSNotFound, readMoreRange.location != NSNotFound else { return }

        let renderedBodyColor = rendered.attribute(
            .foregroundColor,
            at: bodyRange.location,
            effectiveRange: nil
        ) as? UIColor
        let renderedReadMoreColor = rendered.attribute(
            .foregroundColor,
            at: readMoreRange.location,
            effectiveRange: nil
        ) as? UIColor
        let lightTraits = UITraitCollection(userInterfaceStyle: .light)
        let darkTraits = UITraitCollection(userInterfaceStyle: .dark)

        #expect(renderedBodyColor?.isEqual(bodyColor) == true)
        #expect(
            renderedReadMoreColor?.resolvedColor(with: lightTraits)
                .isEqual(UIColor.link.resolvedColor(with: lightTraits)) == true
        )
        #expect(
            renderedReadMoreColor?.resolvedColor(with: darkTraits)
                .isEqual(UIColor.link.resolvedColor(with: darkTraits)) == true
        )
        #expect(rendered.attribute(.link, at: readMoreRange.location, effectiveRange: nil) == nil)
        #expect(!rendered.string.contains(HTMLReadMoreMarker.start))
        #expect(!rendered.string.contains(HTMLReadMoreMarker.end))
    }

    @Test
    @MainActor
    func outOfBandReadMoreAppendsLinkStyledLabelWithoutMarkers() async throws {
        let bodyColor = UIColor(red: 0.18, green: 0.42, blue: 0.27, alpha: 1)
        let truncated = #"<p><strong>Body text that is truncated</strong></p>"#
            .htmlTruncatedContent(maxLength: 4, readMoreText: "Read more")

        #expect(truncated.readMoreText == "Read more")
        #expect(!truncated.html.contains(HTMLReadMoreMarker.start))
        #expect(!truncated.html.contains(HTMLReadMoreMarker.end))

        let rendered = try await HTMLTextRenderer.attributedString(
            cacheKey: UUID().uuidString,
            html: truncated.html,
            uiFont: .preferredFont(forTextStyle: .body),
            uiColor: bodyColor,
            readMoreText: truncated.readMoreText
        )
        let renderedText = rendered.string as NSString
        let bodyRange = renderedText.range(of: "Body")
        let readMoreRange = renderedText.range(of: "Read more")

        #expect(bodyRange.location != NSNotFound)
        #expect(readMoreRange.location != NSNotFound)
        guard bodyRange.location != NSNotFound, readMoreRange.location != NSNotFound else { return }

        let renderedBodyColor = rendered.attribute(
            .foregroundColor,
            at: bodyRange.location,
            effectiveRange: nil
        ) as? UIColor
        let renderedReadMoreColor = rendered.attribute(
            .foregroundColor,
            at: readMoreRange.location,
            effectiveRange: nil
        ) as? UIColor

        #expect(renderedBodyColor?.isEqual(bodyColor) == true)
        #expect(renderedReadMoreColor == UIColor.link)
        #expect(rendered.attribute(.link, at: readMoreRange.location, effectiveRange: nil) == nil)
    }

    @Test
    @MainActor
    func untrustedReadMoreMarkersAndEntitiesAreNotStyledAsReadMoreByDefault() async throws {
        let bodyColor = UIColor(red: 0.18, green: 0.42, blue: 0.27, alpha: 1)
        let payloads = [
            "Hello \(HTMLReadMoreMarker.start)Fake\(HTMLReadMoreMarker.end)",
            "<p>Hello &#xE000;Fake&#xE001;</p>"
        ]

        for payload in payloads {
            let rendered = try await HTMLTextRenderer.attributedString(
                cacheKey: UUID().uuidString,
                html: payload,
                uiFont: .preferredFont(forTextStyle: .body),
                uiColor: bodyColor
            )
            let renderedText = rendered.string as NSString
            let fakeRange = renderedText.range(of: "Fake")
            #expect(fakeRange.location != NSNotFound)
            guard fakeRange.location != NSNotFound else { continue }

            let fakeColor = rendered.attribute(
                .foregroundColor,
                at: fakeRange.location,
                effectiveRange: nil
            ) as? UIColor
            #expect(fakeColor?.isEqual(bodyColor) == true)
            #expect(rendered.attribute(.link, at: fakeRange.location, effectiveRange: nil) == nil)
        }
    }
}

@MainActor
struct HTMLTextRendererTests {
    @Test
    func selectedFontKeepsSemanticBoldItalicAndMonospaceTraits() throws {
        let source = NSMutableAttributedString(string: "bold italic code")
        source.addAttribute(.font, value: UIFont.boldSystemFont(ofSize: 13), range: NSRange(location: 0, length: 4))
        source.addAttribute(.font, value: UIFont.italicSystemFont(ofSize: 13), range: NSRange(location: 5, length: 6))
        source.addAttribute(
            .font,
            value: UIFont.monospacedSystemFont(ofSize: 13, weight: .regular),
            range: NSRange(location: 12, length: 4)
        )

        let selectedFont = UIFont.systemFont(ofSize: 21)
        let rendered = HTMLTextRenderer.styledAttributedString(
            from: source,
            uiFont: selectedFont,
            uiColor: .label
        )

        let bold = try #require(rendered.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        let italic = try #require(rendered.attribute(.font, at: 5, effectiveRange: nil) as? UIFont)
        let monospace = try #require(rendered.attribute(.font, at: 12, effectiveRange: nil) as? UIFont)

        #expect(bold.pointSize == selectedFont.pointSize)
        #expect(italic.pointSize == selectedFont.pointSize)
        #expect(monospace.pointSize == selectedFont.pointSize)
        #expect(bold.fontDescriptor.symbolicTraits.contains(.traitBold))
        #expect(italic.fontDescriptor.symbolicTraits.contains(.traitItalic))
        #expect(monospace.fontDescriptor.symbolicTraits.contains(.traitMonoSpace))
    }

    @Test
    func linksUseUIKitDynamicLinkColor() throws {
        let source = NSMutableAttributedString(string: "link")
        source.addAttribute(.link, value: "https://example.com", range: NSRange(location: 0, length: 4))

        let rendered = HTMLTextRenderer.styledAttributedString(
            from: source,
            uiFont: .systemFont(ofSize: 17),
            uiColor: .label
        )
        let linkColor = try #require(rendered.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor)

        #expect(linkColor == UIColor.link)
    }

    @Test
    func requiresHTMLParsingDetectsGraphemeClusteredLessThanAndAmpersand() {
        #expect(HTMLTextRenderer.requiresHTMLParsing("\u{0600}<a href=\"https://example.com\">x</a>"))
        #expect(HTMLTextRenderer.requiresHTMLParsing("\u{0600}&amp;"))
        #expect(!HTMLTextRenderer.requiresHTMLParsing("Plain text without HTML"))
    }

    @Test
    func attributedStringSanitizesHTMLBeforeImport() async throws {
        let bodyColor = UIColor(red: 0.2, green: 0.3, blue: 0.4, alpha: 1)
        let input = """
        <script>evil()</script>
        <style>body { color: red; }</style>
        <p><a href="shortcuts://run-shortcut?name=pwn">Bad</a> <a href="https://example.com">Good</a></p>
        """

        let rendered = try await HTMLTextRenderer.attributedString(
            cacheKey: UUID().uuidString,
            html: input,
            uiFont: .systemFont(ofSize: 17),
            uiColor: bodyColor
        )
        let text = rendered.string as NSString
        #expect(!rendered.string.contains("evil()"))
        #expect(!rendered.string.contains("color: red"))

        let badRange = text.range(of: "Bad")
        let goodRange = text.range(of: "Good")
        #expect(badRange.location != NSNotFound)
        #expect(goodRange.location != NSNotFound)
        guard badRange.location != NSNotFound, goodRange.location != NSNotFound else { return }

        #expect(rendered.attribute(.link, at: badRange.location, effectiveRange: nil) == nil)
        let badColor = rendered.attribute(.foregroundColor, at: badRange.location, effectiveRange: nil) as? UIColor
        #expect(badColor?.isEqual(bodyColor) == true)
        #expect(rendered.attribute(.link, at: goodRange.location, effectiveRange: nil) != nil)
    }

    @Test
    func styledAttributedStringRemovesDisallowedLinkSchemes() throws {
        let bodyColor = UIColor(red: 0.1, green: 0.2, blue: 0.3, alpha: 1)
        let source = NSMutableAttributedString(string: "custom app js file https")
        source.addAttribute(
            .link,
            value: try #require(URL(string: "shortcuts://run-shortcut?name=pwn")),
            range: NSRange(location: 0, length: 6)
        )
        source.addAttribute(.link, value: "hackerspub://post/1", range: NSRange(location: 7, length: 3))
        source.addAttribute(.link, value: "javascript:alert(1)", range: NSRange(location: 11, length: 2))
        source.addAttribute(.link, value: "file:///etc/passwd", range: NSRange(location: 14, length: 4))
        source.addAttribute(.link, value: "https://example.com", range: NSRange(location: 19, length: 5))

        let rendered = HTMLTextRenderer.styledAttributedString(
            from: source,
            uiFont: .systemFont(ofSize: 17),
            uiColor: bodyColor
        )

        for disallowedIndex in [0, 7, 11, 14] {
            #expect(rendered.attribute(.link, at: disallowedIndex, effectiveRange: nil) == nil)
            let color = rendered.attribute(.foregroundColor, at: disallowedIndex, effectiveRange: nil) as? UIColor
            #expect(color?.isEqual(bodyColor) == true)
        }

        #expect(rendered.attribute(.link, at: 19, effectiveRange: nil) != nil)
        let allowedColor = rendered.attribute(.foregroundColor, at: 19, effectiveRange: nil) as? UIColor
        #expect(allowedColor == UIColor.link)
    }
}
