import Foundation

// MARK: - Options

/// Configuration for HTML string truncation.
public struct HTMLTruncateOptions: Sendable {
    public let keepImageTag: Bool
    public let ellipsis: String

    public init(
        keepImageTag: Bool = false,
        ellipsis: String = "\u{2026}"
    ) {
        self.keepImageTag = keepImageTag
        self.ellipsis = ellipsis
    }
}

/// Result of truncating HTML while keeping any read-more label out-of-band
/// so untrusted HTML cannot spoof read-more styling via marker characters.
public struct HTMLTruncatedContent: Equatable, Sendable {
    public let html: String
    public let readMoreText: String?

    public init(html: String, readMoreText: String? = nil) {
        self.html = html
        self.readMoreText = readMoreText
    }
}

// MARK: - String Extension

public extension String {
    /// Truncate an HTML string by visible text length while preserving tag structure.
    ///
    /// The implementation counts only visible text characters (excluding HTML tags)
    /// and closes any open tags after the truncation point. HTML entities such as
    /// `&amp;` count as a single visible character. Any read-more label is returned
    /// out-of-band, so untrusted HTML cannot spoof it.
    func htmlTruncatedContent(
        maxLength: Int,
        readMoreText: String? = nil,
        keepImageTag: Bool = false,
        ellipsis: String = "\u{2026}"
    ) -> HTMLTruncatedContent {
        guard maxLength > 0 else {
            return HTMLTruncatedContent(html: "", readMoreText: nil)
        }

        return HTMLSafeTruncator.truncateContent(
            html: self,
            limit: maxLength,
            readMoreText: readMoreText,
            options: HTMLTruncateOptions(
                keepImageTag: keepImageTag,
                ellipsis: ellipsis
            )
        )
    }
}

// MARK: - HTMLSafeTruncator

/// A stateless truncator that walks an HTML string token-by-token,
/// counting only visible text towards the limit while preserving the full
/// tag structure.
enum HTMLSafeTruncator {
    /// Truncate *html* so that at most *limit* visible characters remain, and
    /// keep any read-more label out-of-band.
    static func truncateContent(
        html: String,
        limit: Int,
        readMoreText: String?,
        options: HTMLTruncateOptions
    ) -> HTMLTruncatedContent {
        let tokens = HTMLTokenizer.tokenize(html)
        let visibleLength = visibleTextLength(of: tokens)

        guard visibleLength > limit else {
            return HTMLTruncatedContent(
                html: rebuildSafe(tokens: tokens, options: options),
                readMoreText: nil
            )
        }

        return HTMLTruncatedContent(
            html: buildTruncatedOutput(tokens: tokens, limit: limit, options: options),
            readMoreText: readMoreText.flatMap { $0.isEmpty ? nil : $0 }
        )
    }
}

// MARK: - Safe Rebuild

private struct HTMLTruncationState {
    var result = ""
    var tagStack: [String] = []
    var counted = 0
}

private extension HTMLSafeTruncator {
    /// Rebuild the HTML from tokens, stripping unsafe (script/style) content.
    static func rebuildSafe(tokens: [HTMLToken], options: HTMLTruncateOptions) -> String {
        var result = ""
        for token in tokens {
            appendSafeRebuiltToken(token, result: &result, options: options)
        }
        return result
    }
}

// MARK: - Output Builder

private extension HTMLSafeTruncator {
    static func buildTruncatedOutput(
        tokens: [HTMLToken],
        limit: Int,
        options: HTMLTruncateOptions
    ) -> String {
        var state = HTMLTruncationState()

        for token in tokens {
            if state.counted >= limit {
                break
            }
            processToken(
                token,
                state: &state,
                limit: limit,
                options: options
            )
        }

        state.result += options.ellipsis
        appendClosingTags(to: &state.result, tagStack: state.tagStack)
        return state.result
    }

    static func processToken(
        _ token: HTMLToken,
        state: inout HTMLTruncationState,
        limit: Int,
        options: HTMLTruncateOptions
    ) {
        switch token {
        case let .text(value):
            let (appended, consumed) = truncateVisibleText(value, remaining: limit - state.counted)
            state.result += appended
            state.counted += consumed
        case let .entity(raw, _):
            guard state.counted < limit else { return }
            state.result += raw
            state.counted += 1
        case let .openTag(raw, name):
            processOpenTag(raw: raw, name: name, result: &state.result, tagStack: &state.tagStack)
        case let .closeTag(raw, name):
            processCloseTag(raw: raw, name: name, result: &state.result, tagStack: &state.tagStack)
        case let .voidTag(raw, name):
            if isCustomEmoji(raw: raw, name: name) {
                guard state.counted < limit else { return }
                state.counted += 1
            }
            appendSafeVoidTag(raw: raw, name: name, result: &state.result, options: options)
        case .unsafeContent:
            break
        }
    }

    /// Custom emoji are part of the text: they are kept without other images
    /// and count as one character.
    static func isCustomEmoji(raw: String, name: String) -> Bool {
        name.lowercased() == "img" && HTMLCustomEmoji.shortcode(inImageTag: raw) != nil
    }

    static func appendSafeRebuiltToken(
        _ token: HTMLToken,
        result: inout String,
        options: HTMLTruncateOptions
    ) {
        switch token {
        case let .text(value):
            result += value
        case let .entity(raw, _):
            result += raw
        case let .openTag(raw, name), let .closeTag(raw, name):
            appendSafeTag(raw: raw, name: name, result: &result)
        case let .voidTag(raw, name):
            appendSafeVoidTag(raw: raw, name: name, result: &result, options: options)
        case .unsafeContent:
            break
        }
    }

    static func appendSafeTag(raw: String, name: String, result: inout String) {
        guard !HTMLConstants.unsafeTags.contains(name.lowercased()) else { return }
        result += raw
    }

    static func appendSafeVoidTag(
        raw: String,
        name: String,
        result: inout String,
        options: HTMLTruncateOptions
    ) {
        guard !HTMLConstants.unsafeTags.contains(name.lowercased()) else { return }
        guard options.keepImageTag || name.lowercased() != "img" || isCustomEmoji(raw: raw, name: name) else {
            return
        }
        result += raw
    }

    static func processOpenTag(
        raw: String,
        name: String,
        result: inout String,
        tagStack: inout [String]
    ) {
        guard !HTMLConstants.unsafeTags.contains(name.lowercased()) else { return }
        result += raw
        if !HTMLConstants.voidTags.contains(name.lowercased()) {
            tagStack.append(name)
        }
    }

    static func processCloseTag(
        raw: String,
        name: String,
        result: inout String,
        tagStack: inout [String]
    ) {
        guard !HTMLConstants.unsafeTags.contains(name.lowercased()) else { return }
        if let idx = tagStack.lastIndex(where: {
            $0.caseInsensitiveCompare(name) == .orderedSame
        }) {
            tagStack.remove(at: idx)
        }
        result += raw
    }

    static func appendClosingTags(to result: inout String, tagStack: [String]) {
        let tagsToClose = tagStack.reversed()
            .filter { !HTMLConstants.omitCloseTags.contains($0.lowercased()) }
        for tag in tagsToClose {
            result += "</\(tag)>"
        }
    }

    static func truncateVisibleText(
        _ text: String,
        remaining: Int
    ) -> (appended: String, consumed: Int) {
        guard remaining > 0 else { return ("", 0) }
        var count = 0
        var endIndex = text.startIndex
        for idx in text.indices {
            if count >= remaining {
                break
            }
            endIndex = text.index(after: idx)
            count += 1
        }
        return (String(text[text.startIndex ..< endIndex]), count)
    }

    static func visibleTextLength(of tokens: [HTMLToken]) -> Int {
        tokens.reduce(0) { acc, token in
            switch token {
            case let .text(value): return acc + value.count
            case .entity: return acc + 1
            case let .voidTag(raw, name) where isCustomEmoji(raw: raw, name: name): return acc + 1
            default: return acc
            }
        }
    }
}
