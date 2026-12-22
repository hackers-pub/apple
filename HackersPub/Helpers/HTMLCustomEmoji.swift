/// The server renders a custom emoji as an image whose alternative text is its
/// shortcode between colons, such as `:party_parrot:`.
enum HTMLCustomEmoji {
    /// The class the sanitizer gives to emoji images. Remote markup cannot use
    /// it, because the sanitizer drops every remote `class` attribute.
    static let cssClass = "custom-emoji"

    static func isShortcode(_ text: String) -> Bool {
        let bytes = text.utf8
        guard (3 ... 100).contains(bytes.count), bytes.first == HTMLASCII.colon, bytes.last == HTMLASCII.colon else {
            return false
        }
        return bytes.dropFirst().dropLast().allSatisfy {
            $0.isASCIILetter || $0.isASCIIDigit || $0 == HTMLASCII.underscore || $0 == HTMLASCII.hyphen
        }
    }

    /// The shortcode of an `<img>` tag that shows a custom emoji.
    static func shortcode(inImageTag tag: String) -> String? {
        guard let alternativeText = HTMLServerContentSanitizer.attribute("alt", inTag: tag),
              isShortcode(alternativeText)
        else {
            return nil
        }
        return alternativeText
    }
}
