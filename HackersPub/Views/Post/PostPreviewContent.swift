import Foundation

/// Prepares a post's HTML for a feed row.
enum PostPreviewContent {
    static func make(from content: String, maxLength: Int) -> HTMLTruncatedContent {
        make(
            from: content,
            maxLength: maxLength,
            readMoreText: String(localized: "truncate.readMore", defaultValue: "Read more")
        )
    }

    static func make(from content: String, maxLength: Int, readMoreText: String) -> HTMLTruncatedContent {
        let sanitized = HTMLServerContentSanitizer.sanitize(content)
        guard maxLength != MarkdownMaxLengthPreference.unlimitedValue else {
            return HTMLTruncatedContent(html: sanitized, readMoreText: nil)
        }
        return sanitized.htmlTruncatedContent(maxLength: maxLength, readMoreText: readMoreText)
    }
}
