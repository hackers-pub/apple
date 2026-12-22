import Foundation

enum ActorNameFormatter {
    /// A display name as plain text. `rawName` is already plain; `name` is HTML
    /// with escaped text and custom emoji images.
    static func plain(name: String?, rawName: String?, handle: String) -> String {
        if let rawName, let text = nonBlank(rawName) {
            return text
        }
        if let name, let text = nonBlank(plainText(fromHTML: name)) {
            return text
        }
        return handle
    }

    private static func nonBlank(_ text: String) -> String? {
        let collapsed = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return collapsed.isEmpty ? nil : collapsed
    }

    private static func plainText(fromHTML html: String) -> String {
        let emojiImage = /<img\b[^>]*?\balt\s*=\s*(?:"([^"]*)"|'([^']*)')[^>]*>/.ignoresCase()
        let withEmojiNames = html.replacing(emojiImage) { match in
            String(match.output.1 ?? match.output.2 ?? "")
        }
        let withoutTags = withEmojiNames.replacing(/<\/?[A-Za-z][^>]*>/, with: "")
        // One pass, so that text that spells out an entity stays as written.
        return withoutTags.replacing(/&(?:#([0-9]{1,7})|#[xX]([0-9A-Fa-f]{1,6})|([A-Za-z]+));/) { match in
            if let decimal = match.output.1 {
                return character(for: UInt32(decimal)) ?? String(match.output.0)
            }
            if let hexadecimal = match.output.2 {
                return character(for: UInt32(hexadecimal, radix: 16)) ?? String(match.output.0)
            }
            return match.output.3.flatMap { namedEntities[String($0)] } ?? String(match.output.0)
        }
    }

    private static func character(for value: UInt32?) -> String? {
        guard let value, value != 0, let scalar = Unicode.Scalar(value) else { return nil }
        return String(Character(scalar))
    }

    private static let namedEntities = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " "
    ]
}
