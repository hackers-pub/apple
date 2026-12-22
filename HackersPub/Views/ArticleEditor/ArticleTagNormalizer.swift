import Foundation

enum ArticleTagNormalizer {
    static func merged(existing tags: [String], input: String) -> [String] {
        normalized(tags + normalizedInput(input))
    }

    private static func normalizedInput(_ input: String) -> [String] {
        input
            .split { character in
                character == "," || character.isWhitespace
            }
            .map { String($0) }
    }

    private static func normalized(_ values: [String]) -> [String] {
        var seen: Set<String> = []
        return values.compactMap { value in
            let tag = value
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            guard !tag.isEmpty else { return nil }
            let key = tag.lowercased()
            guard seen.insert(key).inserted else { return nil }
            return tag
        }
    }
}
