import Foundation

/// Read-only post data for lightweight surfaces such as notifications.
///
/// This deliberately excludes viewer state and every mutation capability. A
/// notification payload must be converted to this value before rendering, so it
/// cannot be passed to `PostView` or its interaction controls.
protocol PostPreviewProtocol {
    var route: NotificationPostPreviewRoute? { get }
    var author: PostPreviewAuthor? { get }
    var title: String? { get }
    var published: String? { get }
    /// Plain text from the server; empty for a sensitive post without a warning.
    var excerpt: String? { get }
    var summary: String? { get }
    var sensitive: Bool { get }
    var media: [PostPreviewMedia] { get }
}

struct NotificationPostPreviewRoute: Equatable {
    let postID: String

    init?(postID: String?) {
        guard let postID = nonemptyPreviewText(postID),
              !postID.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        else {
            return nil
        }

        self.postID = postID
    }
}

struct PostPreviewAuthor: Equatable {
    /// Plain text.
    let name: String?
    /// The custom emoji in the name.
    let nameEmoji: [String: URL]
    let handle: String?
    let avatarURL: URL?

    init(name: String?, nameEmoji: [String: URL] = [:], handle: String?, avatarURL: String?) {
        self.name = name
        self.nameEmoji = nameEmoji
        self.handle = handle
        self.avatarURL = previewImageURL(from: avatarURL)
    }
}

struct PostPreviewMedia: Equatable {
    let url: URL?
    let thumbnailURL: URL?
    let alt: String?
    let mimeType: String
    let sensitive: Bool

    init(url: String?, thumbnailURL: String?, alt: String?, mimeType: String, sensitive: Bool) {
        self.url = previewImageURL(from: url)
        self.thumbnailURL = previewImageURL(from: thumbnailURL)
        self.alt = alt
        self.mimeType = mimeType
        self.sensitive = sensitive
    }

    var displayURL: URL? {
        thumbnailURL ?? (mimeType.hasPrefix("image/") ? url : nil)
    }
}

struct NotificationPostPreview: PostPreviewProtocol, Equatable {
    let route: NotificationPostPreviewRoute?
    let author: PostPreviewAuthor?
    let title: String?
    let published: String?
    let excerpt: String?
    let summary: String?
    let sensitive: Bool
    let media: [PostPreviewMedia]

    init(
        postID: String?,
        author: PostPreviewAuthor?,
        title: String?,
        published: String?,
        excerpt: String?,
        summary: String?,
        sensitive: Bool,
        media: [PostPreviewMedia]
    ) {
        route = NotificationPostPreviewRoute(postID: postID)
        self.author = author
        self.title = title
        self.published = published
        self.excerpt = excerpt
        self.summary = summary
        self.sensitive = sensitive
        self.media = media
    }

    init(_ post: HackersPub.NotificationPostPreviewFields) {
        self.init(
            postID: post.id,
            author: PostPreviewAuthor(
                name: ActorNameFormatter.plain(
                    name: post.actor.name,
                    rawName: post.actor.rawName,
                    handle: post.actor.handle
                ),
                nameEmoji: HTMLCustomEmoji.sources(in: post.actor.name),
                handle: post.actor.handle,
                avatarURL: post.actor.avatarUrl
            ),
            title: post.name,
            published: post.published,
            excerpt: post.excerpt,
            summary: post.summary,
            sensitive: post.sensitive,
            media: post.media.map {
                PostPreviewMedia(
                    url: $0.url,
                    thumbnailURL: $0.thumbnailUrl,
                    alt: $0.alt,
                    mimeType: $0.type,
                    sensitive: $0.sensitive
                )
            }
        )
    }
}

/// The only interaction a notification preview may expose. It intentionally has
/// no reaction, bookmark, share, edit, or delete case.
enum NotificationPostPreviewAction: Equatable {
    case openDetail(postID: String)
}

struct NotificationPostPreviewPresentation: Equatable {
    let authorName: String?
    let authorNameEmoji: [String: URL]
    let authorHandle: String?
    let authorAvatarURL: URL?
    let title: String?
    let body: String?
    let published: String?
    let thumbnailURL: URL?
    let thumbnailAlt: String?
    let action: NotificationPostPreviewAction?
    /// The author asked for a warning. The body is then the warning itself, and
    /// the thumbnail is left out; the opened post offers to show both.
    let isSensitive: Bool

    init(preview: any PostPreviewProtocol) {
        let authorName = preview.author?.name.flatMap(nonemptyPreviewText)
        let authorHandle = preview.author?.handle.flatMap(nonemptyPreviewText)

        if let authorName {
            self.authorName = authorName
            self.authorHandle = authorHandle == authorName ? nil : authorHandle
            authorAvatarURL = preview.author?.avatarURL
        } else {
            self.authorName = authorHandle
            self.authorHandle = nil
            authorAvatarURL = authorHandle == nil ? nil : preview.author?.avatarURL
        }

        authorNameEmoji = preview.author?.nameEmoji ?? [:]
        title = preview.title.flatMap(previewPlainText)
        body = preview.summary.flatMap(previewPlainText) ?? preview.excerpt.flatMap(collapsedPreviewText)
        published = nonemptyPreviewText(preview.published)

        isSensitive = preview.sensitive
        let thumbnail = preview.sensitive ? nil : preview.media.first { !$0.sensitive && $0.displayURL != nil }
        thumbnailURL = thumbnail?.displayURL
        thumbnailAlt = thumbnail?.alt.flatMap(previewPlainText)
        action = preview.route.map { .openDetail(postID: $0.postID) }
    }

    var accessibilityLabel: String {
        [
            authorName, title,
            isSensitive ? NSLocalizedString("sensitive.post.title", comment: "Hidden post heading") : nil,
            body, thumbnailAlt, published.map { DateFormatHelper.relativeTime(from: $0) }
        ]
            .compactMap { $0 }
            .joined(separator: ", ")
    }
}

private let previewDiscardContentsTags: Set<String> = [
    "form", "frameset", "iframe", "math", "object", "script", "style", "svg", "template"
]

func previewPlainText(_ html: String) -> String? {
    let utf8 = html.utf8
    var outputBytes: [UInt8] = []
    outputBytes.reserveCapacity(utf8.count)
    var index = utf8.startIndex
    var tagEndScanner = HTMLUTF8TagEndScanner(utf8: utf8)

    while index < utf8.endIndex {
        if utf8[index] != HTMLASCII.lessThan {
            let textStart = index
            repeat {
                index = utf8.index(after: index)
            } while index < utf8.endIndex && utf8[index] != HTMLASCII.lessThan
            let rawText = String(decoding: utf8[textStart ..< index], as: UTF8.self)
            outputBytes.append(contentsOf: decodePreviewHTMLEntities(rawText).utf8)
            continue
        }

        if HTMLUTF8Scanner.hasPrefix("<!--", in: utf8, at: index) {
            index = HTMLUTF8Scanner.indexAfter("-->", in: utf8, from: index) ?? utf8.endIndex
            appendPreviewSpaceSeparator(to: &outputBytes)
            continue
        }

        let afterLT = utf8.index(after: index)
        if afterLT < utf8.endIndex,
           utf8[afterLT] == HTMLASCII.exclamation || utf8[afterLT] == HTMLASCII.question
        {
            if let declarationEnd = tagEndScanner.tagEnd(from: afterLT) {
                index = utf8.index(after: declarationEnd)
            } else {
                index = utf8.endIndex
            }
            appendPreviewSpaceSeparator(to: &outputBytes)
            continue
        }

        guard let prefix = previewTagStartPrefix(in: utf8, after: afterLT),
              let tagEnd = tagEndScanner.tagEnd(from: afterLT)
        else {
            outputBytes.append(HTMLASCII.lessThan)
            index = afterLT
            continue
        }

        var nameEnd = prefix.nameStart
        while nameEnd < tagEnd, utf8[nameEnd].isHTMLTagNameByte {
            nameEnd = utf8.index(after: nameEnd)
        }
        guard nameEnd > prefix.nameStart else {
            outputBytes.append(HTMLASCII.lessThan)
            index = afterLT
            continue
        }

        let tagName = HTMLUTF8Scanner.lowercasedASCIIString(in: utf8, from: prefix.nameStart, to: nameEnd)
        let afterTag = utf8.index(after: tagEnd)

        if !prefix.isClosing, previewDiscardContentsTags.contains(tagName) {
            index = HTMLRawTextScanner.indexAfterClosingTag(named: tagName, in: html, from: afterTag)
                ?? utf8.endIndex
            appendPreviewSpaceSeparator(to: &outputBytes)
            continue
        }

        if !prefix.isClosing,
           tagName == "img",
           let alt = parsePreviewAttribute(named: "alt", in: utf8, from: nameEnd, to: tagEnd)
        {
            let decodedAlt = decodePreviewHTMLEntities(alt)
            if !decodedAlt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                appendPreviewSpaceSeparator(to: &outputBytes)
                outputBytes.append(contentsOf: decodedAlt.utf8)
            }
        }

        index = afterTag
        appendPreviewSpaceSeparator(to: &outputBytes)
    }

    let text = String(decoding: outputBytes, as: UTF8.self)
        .split(whereSeparator: \.isWhitespace)
        .joined(separator: " ")
    return nonemptyPreviewText(text)
}

func decodePreviewHTMLEntities(_ value: String) -> String {
    let utf8 = value.utf8
    var output: [UInt8] = []
    output.reserveCapacity(utf8.count)
    var index = utf8.startIndex

    while index < utf8.endIndex {
        guard utf8[index] == HTMLASCII.ampersand else {
            let runStart = index
            repeat {
                index = utf8.index(after: index)
            } while index < utf8.endIndex && utf8[index] != HTMLASCII.ampersand
            output.append(contentsOf: utf8[runStart ..< index])
            continue
        }

        if let (decodedBytes, nextIndex) = decodeSingleHTMLEntity(in: utf8, at: index) {
            output.append(contentsOf: decodedBytes)
            index = nextIndex
        } else {
            output.append(HTMLASCII.ampersand)
            index = utf8.index(after: index)
        }
    }

    return String(decoding: output, as: UTF8.self)
}

private func decodeSingleHTMLEntity(
    in utf8: String.UTF8View,
    at start: String.Index
) -> ([UInt8], String.Index)? {
    if HTMLUTF8Scanner.hasPrefix("&lt;", in: utf8, at: start, caseInsensitive: true) {
        return ([HTMLASCII.lessThan], utf8.index(start, offsetBy: 4))
    }
    if HTMLUTF8Scanner.hasPrefix("&gt;", in: utf8, at: start, caseInsensitive: true) {
        return ([HTMLASCII.greaterThan], utf8.index(start, offsetBy: 4))
    }
    if HTMLUTF8Scanner.hasPrefix("&quot;", in: utf8, at: start, caseInsensitive: true) {
        return ([HTMLASCII.doubleQuote], utf8.index(start, offsetBy: 6))
    }
    if HTMLUTF8Scanner.hasPrefix("&apos;", in: utf8, at: start, caseInsensitive: true) {
        return ([HTMLASCII.singleQuote], utf8.index(start, offsetBy: 6))
    }
    if HTMLUTF8Scanner.hasPrefix("&nbsp;", in: utf8, at: start, caseInsensitive: true) {
        return ([HTMLASCII.space], utf8.index(start, offsetBy: 6))
    }
    if HTMLUTF8Scanner.hasPrefix("&amp;", in: utf8, at: start, caseInsensitive: true) {
        return ([HTMLASCII.ampersand], utf8.index(start, offsetBy: 5))
    }

    let afterAmp = utf8.index(after: start)
    guard afterAmp < utf8.endIndex, utf8[afterAmp] == HTMLASCII.hash else {
        return nil
    }

    var probe = utf8.index(after: afterAmp)
    guard probe < utf8.endIndex else { return nil }

    let isHex: Bool
    if utf8[probe].lowercasedASCII == 0x78 {
        isHex = true
        probe = utf8.index(after: probe)
    } else {
        isHex = false
    }

    var codePoint: UInt32 = 0
    var digitCount = 0
    while probe < utf8.endIndex, utf8[probe] != HTMLASCII.semicolon {
        let byte = utf8[probe]
        let digit: UInt32
        if isHex {
            if byte.isASCIIDigit {
                digit = UInt32(byte - 0x30)
            } else if (0x41 ... 0x46).contains(byte) {
                digit = UInt32(byte - 0x41 + 10)
            } else if (0x61 ... 0x66).contains(byte) {
                digit = UInt32(byte - 0x61 + 10)
            } else {
                return nil
            }
            codePoint = codePoint &* 16 &+ digit
        } else {
            guard byte.isASCIIDigit else { return nil }
            digit = UInt32(byte - 0x30)
            codePoint = codePoint &* 10 &+ digit
        }

        digitCount += 1
        if digitCount > 8 || codePoint > 0x10FFFF {
            return nil
        }
        probe = utf8.index(after: probe)
    }

    guard digitCount > 0,
          probe < utf8.endIndex,
          utf8[probe] == HTMLASCII.semicolon,
          codePoint > 0,
          let scalar = Unicode.Scalar(codePoint)
    else {
        return nil
    }

    return (Array(String(scalar).utf8), utf8.index(after: probe))
}

private struct PreviewTagStartPrefix {
    let isClosing: Bool
    let nameStart: String.Index
}

private func previewTagStartPrefix(
    in utf8: String.UTF8View,
    after afterLT: String.Index
) -> PreviewTagStartPrefix? {
    guard afterLT < utf8.endIndex else { return nil }
    let firstByte = utf8[afterLT]

    if firstByte.isASCIILetter {
        return PreviewTagStartPrefix(isClosing: false, nameStart: afterLT)
    }

    guard firstByte == HTMLASCII.slash else { return nil }
    var probe = utf8.index(after: afterLT)
    while probe < utf8.endIndex, utf8[probe].isHTMLWhitespace {
        probe = utf8.index(after: probe)
    }
    guard probe < utf8.endIndex, utf8[probe].isASCIILetter else { return nil }
    return PreviewTagStartPrefix(isClosing: true, nameStart: probe)
}

private func parsePreviewAttribute(
    named targetName: String,
    in utf8: String.UTF8View,
    from start: String.Index,
    to end: String.Index
) -> String? {
    var index = start

    while index < end {
        while index < end, utf8[index].isHTMLWhitespace {
            index = utf8.index(after: index)
        }
        guard index < end else { break }

        let nameStart = index
        while index < end, utf8[index].isHTMLAttributeNameByte {
            index = utf8.index(after: index)
        }
        guard index > nameStart else {
            index = utf8.index(after: index)
            continue
        }

        let name = HTMLUTF8Scanner.lowercasedASCIIString(in: utf8, from: nameStart, to: index)
        while index < end, utf8[index].isHTMLWhitespace {
            index = utf8.index(after: index)
        }

        var value: String?
        if index < end, utf8[index] == HTMLASCII.equals {
            index = utf8.index(after: index)
            while index < end, utf8[index].isHTMLWhitespace {
                index = utf8.index(after: index)
            }
            value = readPreviewAttributeValue(in: utf8, index: &index, end: end)
        }

        if name == targetName {
            return value
        }
    }

    return nil
}

private func readPreviewAttributeValue(
    in utf8: String.UTF8View,
    index: inout String.Index,
    end: String.Index
) -> String {
    guard index < end else { return "" }

    let firstByte = utf8[index]
    if firstByte == HTMLASCII.doubleQuote || firstByte == HTMLASCII.singleQuote {
        index = utf8.index(after: index)
        let valueStart = index
        while index < end, utf8[index] != firstByte {
            index = utf8.index(after: index)
        }
        let value = String(decoding: utf8[valueStart ..< index], as: UTF8.self)
        if index < end {
            index = utf8.index(after: index)
        }
        return value
    }

    let valueStart = index
    while index < end, !utf8[index].isHTMLUnquotedAttributeValueDelimiter {
        if utf8[index] == HTMLASCII.slash, utf8.index(after: index) == end {
            break
        }
        index = utf8.index(after: index)
    }
    return String(decoding: utf8[valueStart ..< index], as: UTF8.self)
}

private func appendPreviewSpaceSeparator(to outputBytes: inout [UInt8]) {
    guard outputBytes.last?.isHTMLWhitespace != true else { return }
    outputBytes.append(HTMLASCII.space)
}

/// The excerpt is already plain text, so markup characters in it are content.
private func collapsedPreviewText(_ value: String) -> String? {
    nonemptyPreviewText(value.split(whereSeparator: \.isWhitespace).joined(separator: " "))
}

func nonemptyPreviewText(_ value: String?) -> String? {
    guard let value else { return nil }
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
}

private func previewImageURL(from value: String?) -> URL? {
    guard let value = nonemptyPreviewText(value),
          let url = URL(string: value),
          let scheme = url.scheme?.lowercased(),
          ["http", "https"].contains(scheme),
          url.host != nil
    else {
        return nil
    }

    return url
}
