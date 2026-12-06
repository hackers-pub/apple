import Foundation
@testable import HackersPub
import Testing
import UIKit

struct HTMLAttributeCharacterReferenceTests {
    @Test(arguments: [
        "https://example.org/search?a=1&#38;b=2",
        "https://example.org/search?a=1&#x26;b=2",
        "https://example.org/search?a=1&#X26;b=2",
        "https://example.org/search?a=1&#38b=2",
        "https://example.org/search?a=1&amp;b=2",
        "https://example.org/search?a=1&b=2"
    ])
    func sanitizerDecodesAttributeCharacterReferencesExactlyOnce(_ rawHref: String) {
        let result = HTMLServerContentSanitizer.sanitize("<a href=\"\(rawHref)\">link</a>")

        #expect(result == "<a href=\"https://example.org/search?a=1&amp;b=2\">link</a>")
    }

    @Test
    func sanitizerDoesNotDoubleDecodeAnEscapedReference() {
        // `&amp;#38;` is the literal text `&#38;`; it must not collapse to `&`.
        #expect(
            HTMLServerContentSanitizer.decodeCharacterReferences("a&amp;#38;b") == "a&#38;b"
        )
        #expect(
            HTMLServerContentSanitizer.decodeCharacterReferences("&#0;&#xD800;&#x110000;&#128;&unknown;&#;&")
                == "\u{FFFD}\u{FFFD}\u{FFFD}\u{20AC}&unknown;&#;&"
        )
        #expect(HTMLServerContentSanitizer.decodeCharacterReferences("&quot;&#39;&apos;&lt;&gt;") == "\"''<>")
    }

    @Test
    func sanitizerValidatesTheDecodedURLScheme() {
        let result = HTMLServerContentSanitizer.sanitize(
            "<a href=\"&#106;avascript&colon;alert(1)\">a</a><img src=\"&#x6A;avascript:alert(1)\">"
        )

        #expect(result == "<a>a</a><img>")
    }

    @Test
    @MainActor
    func importedLinkDestinationUsesTheDecodedAmpersand() async throws {
        let rendered = try await HTMLTextRenderer.attributedString(
            cacheKey: UUID().uuidString,
            html: "<p><a href=\"https://example.org/search?a=1&#38;b=2\">link</a></p>",
            uiFont: .preferredFont(forTextStyle: .body),
            uiColor: .label
        )
        let linkRange = (rendered.string as NSString).range(of: "link")
        try #require(linkRange.location != NSNotFound)

        let value = rendered.attribute(.link, at: linkRange.location, effectiveRange: nil)
        let destination: String? = switch value {
        case let url as URL: url.absoluteString
        case let string as String: string
        default: nil
        }

        #expect(destination == "https://example.org/search?a=1&b=2")
    }
}
