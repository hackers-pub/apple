/// An entry of an article's table of contents.
struct ArticleTOCItem: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let level: Int
}

/// Reads the table of contents from the headings of an article.
///
/// The server has a list as well, but it can belong to another language version of the article, and
/// its IDs lack the prefix that the headings of the original have.
enum ArticleContentsParser {
    static func items(in html: String) -> [ArticleTOCItem] {
        let heading = /<h([1-6])\b([^>]*)>(.*?)<\/h[1-6]>/.ignoresCase().dotMatchesNewlines()
        return html.matches(of: heading).compactMap { match in
            guard let level = Int(match.output.1),
                  let id = HTMLServerContentSanitizer.attribute("id", inTag: "<h\(match.output.2)>"),
                  HTMLAttributePolicy.isElementID(id)
            else {
                return nil
            }
            let title = title(fromHTML: String(match.output.3))
            return title.isEmpty ? nil : ArticleTOCItem(id: id, title: title, level: level)
        }
    }

    private static func title(fromHTML html: String) -> String {
        let formulaSource = /<annotation\b.*?<\/annotation>/.ignoresCase().dotMatchesNewlines()
        let visible = html.replacing(formulaSource, with: "").replacing(/<img\b[^>]*>/.ignoresCase()) { match in
            HTMLCustomEmoji.shortcode(inImageTag: String(match.output)) ?? ""
        }
        // No space in place of a tag: "`Foo`를" is one word.
        return HTMLServerContentSanitizer.decodeCharacterReferences(visible.replacing(/<\/?[A-Za-z][^>]*>/, with: ""))
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}

/// Remembers the last list, because a view asks often and an article can be long.
@MainActor
final class ArticleContentsList {
    private var html = ""
    private var items: [ArticleTOCItem] = []

    func items(in html: String) -> [ArticleTOCItem] {
        if html != self.html {
            self.html = html
            items = ArticleContentsParser.items(in: html)
        }
        return items
    }
}
