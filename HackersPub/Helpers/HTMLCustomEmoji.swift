import Foundation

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

    /// The picture of each custom emoji in the server's markup, by its shortcode.
    static func sources(in html: String?) -> [String: URL] {
        guard let html, html.contains("<img") else { return [:] }
        return html.matches(of: /<img\b[^>]*>/).reduce(into: [:]) { sources, match in
            let tag = String(match.output)
            guard let shortcode = shortcode(inImageTag: tag),
                  let source = HTMLServerContentSanitizer.attribute("src", inTag: tag),
                  let url = URL(string: source),
                  let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme)
            else {
                return
            }
            sources[shortcode] = url
        }
    }

    enum Piece: Equatable {
        case text(String)
        case emoji(String)
    }

    /// Splits plain text at the shortcodes that have a picture.
    static func pieces(of text: String, known: Set<String>) -> [Piece] {
        var pieces: [Piece] = []
        var plain = ""
        var index = text.startIndex
        while index < text.endIndex {
            if text[index] == ":",
               let end = text[text.index(after: index)...].firstIndex(of: ":"),
               known.contains(String(text[index ... end])) {
                if !plain.isEmpty {
                    pieces.append(.text(plain))
                    plain = ""
                }
                pieces.append(.emoji(String(text[index ... end])))
                index = text.index(after: end)
            } else {
                plain.append(text[index])
                index = text.index(after: index)
            }
        }
        return plain.isEmpty ? pieces : pieces + [.text(plain)]
    }
}
