import Foundation

/// A deliberately small HTML sanitizer for remote server content.
///
/// Rendering CSS is applied by the app, so server markup is limited to the
/// formatting and media elements the renderer supports.  This is independent
/// from feed truncation: every rich WebKit load crosses this boundary.
enum HTMLServerContentSanitizer {
    private static let allowedTags: Set<String> = [
        "a", "article", "audio", "b", "blockquote", "br", "code", "dd", "del", "details", "div", "dl", "dt",
        "em", "figcaption", "figure", "h1", "h2", "h3", "h4", "h5", "h6", "hr", "i", "img", "li",
        "mark", "ol", "p", "picture", "pre", "s", "section", "small", "source", "span", "strong", "sub", "summary",
        "sup", "table", "tbody", "td", "tfoot", "th", "thead", "track", "tr", "u", "ul", "video"
    ]

    private static let voidTags: Set<String> = ["br", "hr", "img", "source", "track"]
    private static let discardContentsTags: Set<String> = [
        "form", "frameset", "iframe", "math", "object", "script", "style", "svg", "template"
    ]
    private static let discardOnlyTags: Set<String> = ["base", "embed", "frame", "link", "meta"]

    private static let globalAttributes: Set<String> = ["title"]
    private static let tagAttributes: [String: Set<String>] = [
        "a": ["href"],
        "audio": ["autoplay", "controls", "loop", "muted", "preload", "src"],
        "img": ["alt", "height", "src", "width"],
        "li": ["value"],
        "ol": ["start", "type"],
        "source": ["src", "type"],
        "td": ["colspan", "rowspan"],
        "th": ["colspan", "rowspan"],
        "track": ["kind", "label", "src", "srclang"],
        "video": ["autoplay", "controls", "height", "loop", "muted", "playsinline", "poster", "preload", "src", "width"]
    ]
    private static let urlAttributes: Set<String> = ["href", "poster", "src"]
    private static let booleanAttributes: Set<String> = ["autoplay", "controls", "loop", "muted", "playsinline"]
    private static let numericAttributes: Set<String> = ["colspan", "height", "rowspan", "start", "value", "width"]

    private struct TagStartPrefix {
        let isClosing: Bool
        let nameStart: String.Index
    }

    private struct Tag {
        let name: String
        let isClosing: Bool
        let attributes: [(name: String, value: String?)]
    }

    /// Counts the bounded work performed on the open-element stack so tests can
    /// assert linear behaviour without relying on wall-clock timing.
    struct WorkMetrics {
        /// Open-stack entries visited while closing elements, including the
        /// implicit closes emitted at end of input.
        var openElementVisits = 0
        /// Comparisons made to find the element a closing tag closes: one
        /// per-name count probe per closing tag, plus one name comparison per
        /// popped entry. Locating the target by scanning the open stack would
        /// cost one comparison per scanned entry, which an unmatched close
        /// spends on the whole stack.
        var closeLookupComparisons = 0
        /// Bytes and memo entries visited while searching for tag ends and for
        /// the closing tag of discarded elements.
        var tagEndVisits = 0
    }

    /// Open allowed elements in document order plus a per-name count, so an
    /// unmatched closing tag is rejected in O(1) instead of rescanning the stack.
    private struct OpenElementStack {
        private(set) var names: [String] = []
        private var openCounts: [String: Int] = [:]

        mutating func push(_ name: String) {
            names.append(name)
            openCounts[name, default: 0] += 1
        }

        /// Pops through the innermost open `name`, emitting closing tags for it
        /// and every element nested inside it. Each pushed element is popped at
        /// most once, so total work across a document is linear.
        mutating func close(
            _ name: String,
            into outputBytes: inout [UInt8],
            metrics: inout WorkMetrics
        ) {
            metrics.closeLookupComparisons += 1
            guard openCounts[name, default: 0] > 0 else { return }
            while let openTag = names.popLast() {
                metrics.openElementVisits += 1
                decrementCount(of: openTag)
                HTMLServerContentSanitizer.appendClosingTag(named: openTag, to: &outputBytes)
                metrics.closeLookupComparisons += 1
                if openTag == name { return }
            }
        }

        mutating func closeAll(into outputBytes: inout [UInt8], metrics: inout WorkMetrics) {
            while let openTag = names.popLast() {
                metrics.openElementVisits += 1
                HTMLServerContentSanitizer.appendClosingTag(named: openTag, to: &outputBytes)
            }
            openCounts.removeAll()
        }

        private mutating func decrementCount(of name: String) {
            let remaining = openCounts[name, default: 0] - 1
            if remaining > 0 {
                openCounts[name] = remaining
            } else {
                openCounts[name] = nil
            }
        }
    }

    static func sanitize(_ html: String) -> String {
        var metrics = WorkMetrics()
        return sanitize(html, metrics: &metrics)
    }

    static func sanitize(_ html: String, metrics: inout WorkMetrics) -> String {
        let utf8 = html.utf8
        var outputBytes: [UInt8] = []
        outputBytes.reserveCapacity(utf8.count)
        var index = utf8.startIndex
        var tagEndScanner = HTMLUTF8TagEndScanner(utf8: utf8)
        var openTagStack = OpenElementStack()

        while index < utf8.endIndex {
            if utf8[index] != HTMLASCII.lessThan {
                let textStart = index
                repeat {
                    index = utf8.index(after: index)
                } while index < utf8.endIndex && utf8[index] != HTMLASCII.lessThan
                outputBytes.append(contentsOf: utf8[textStart ..< index])
                continue
            }

            if HTMLUTF8Scanner.hasPrefix("<!--", in: utf8, at: index) {
                index = HTMLUTF8Scanner.indexAfter("-->", in: utf8, from: index) ?? utf8.endIndex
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
                continue
            }

            guard let prefix = validTagStartPrefix(in: utf8, after: afterLT),
                  let tagEnd = tagEndScanner.tagEnd(from: afterLT),
                  let tag = parseTag(in: utf8, prefix: prefix, tagEnd: tagEnd)
            else {
                outputBytes.append(contentsOf: "&lt;".utf8)
                index = afterLT
                continue
            }

            index = sanitizedTagEndIndex(
                for: tag,
                in: html,
                after: utf8.index(after: tagEnd),
                outputBytes: &outputBytes,
                openTagStack: &openTagStack,
                metrics: &metrics
            )
        }

        openTagStack.closeAll(into: &outputBytes, metrics: &metrics)
        metrics.tagEndVisits += tagEndScanner.visitCount

        return String(decoding: outputBytes, as: UTF8.self)
    }

    private static func validTagStartPrefix(
        in utf8: String.UTF8View,
        after afterLT: String.Index
    ) -> TagStartPrefix? {
        guard afterLT < utf8.endIndex else { return nil }
        let firstByte = utf8[afterLT]

        if firstByte.isASCIILetter {
            return TagStartPrefix(isClosing: false, nameStart: afterLT)
        }

        guard firstByte == HTMLASCII.slash else { return nil }
        var probe = utf8.index(after: afterLT)
        skipWhitespace(in: utf8, index: &probe, end: utf8.endIndex)
        guard probe < utf8.endIndex, utf8[probe].isASCIILetter else { return nil }
        return TagStartPrefix(isClosing: true, nameStart: probe)
    }

    private static func sanitizedTagEndIndex(
        for tag: Tag,
        in html: String,
        after tagEnd: String.Index,
        outputBytes: inout [UInt8],
        openTagStack: inout OpenElementStack,
        metrics: inout WorkMetrics
    ) -> String.Index {
        if discardContentsTags.contains(tag.name) {
            guard !tag.isClosing, !voidTags.contains(tag.name) else { return tagEnd }
            return indexAfterDiscardedElement(named: tag.name, in: html, from: tagEnd, metrics: &metrics)
        }

        guard !discardOnlyTags.contains(tag.name), allowedTags.contains(tag.name) else {
            return tagEnd
        }

        if tag.isClosing {
            guard !voidTags.contains(tag.name) else { return tagEnd }
            openTagStack.close(tag.name, into: &outputBytes, metrics: &metrics)
            return tagEnd
        }

        outputBytes.append(HTMLASCII.lessThan)
        outputBytes.append(contentsOf: tag.name.utf8)
        for attribute in sanitizedAttributes(for: tag) {
            outputBytes.append(HTMLASCII.space)
            outputBytes.append(contentsOf: attribute.utf8)
        }
        outputBytes.append(HTMLASCII.greaterThan)

        if !voidTags.contains(tag.name) {
            openTagStack.push(tag.name)
        }
        return tagEnd
    }

    private static func appendClosingTag(named name: String, to outputBytes: inout [UInt8]) {
        outputBytes.append(HTMLASCII.lessThan)
        outputBytes.append(HTMLASCII.slash)
        outputBytes.append(contentsOf: name.utf8)
        outputBytes.append(HTMLASCII.greaterThan)
    }

    private static func parseTag(
        in utf8: String.UTF8View,
        prefix: TagStartPrefix,
        tagEnd: String.Index
    ) -> Tag? {
        guard prefix.nameStart < tagEnd else { return nil }

        var nameEnd = prefix.nameStart
        while nameEnd < tagEnd, utf8[nameEnd].isHTMLTagNameByte {
            nameEnd = utf8.index(after: nameEnd)
        }
        guard nameEnd > prefix.nameStart else { return nil }

        let name = HTMLUTF8Scanner.lowercasedASCIIString(in: utf8, from: prefix.nameStart, to: nameEnd)
        let shouldParseAttributes = !prefix.isClosing
            && !discardContentsTags.contains(name)
            && !discardOnlyTags.contains(name)
            && allowedTags.contains(name)

        return Tag(
            name: name,
            isClosing: prefix.isClosing,
            attributes: shouldParseAttributes ? parseAttributes(in: utf8, from: nameEnd, to: tagEnd) : []
        )
    }

    private static func parseAttributes(
        in utf8: String.UTF8View,
        from start: String.Index,
        to end: String.Index
    ) -> [(name: String, value: String?)] {
        var attributes: [(name: String, value: String?)] = []
        var index = start

        while index < end {
            skipWhitespace(in: utf8, index: &index, end: end)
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
            skipWhitespace(in: utf8, index: &index, end: end)

            var value: String?
            if index < end, utf8[index] == HTMLASCII.equals {
                index = utf8.index(after: index)
                skipWhitespace(in: utf8, index: &index, end: end)
                value = readAttributeValue(in: utf8, index: &index, end: end)
            }
            attributes.append((name, value))
        }

        return attributes
    }

    private static func readAttributeValue(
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
            index = utf8.index(after: index)
        }
        return String(decoding: utf8[valueStart ..< index], as: UTF8.self)
    }

    private static func sanitizedAttributes(for tag: Tag) -> [String] {
        let allowed = globalAttributes.union(tagAttributes[tag.name] ?? [])
        var rendered: [String] = []

        for attribute in tag.attributes {
            guard allowed.contains(attribute.name) else { continue }

            if booleanAttributes.contains(attribute.name) {
                rendered.append(attribute.name)
                continue
            }

            guard let rawValue = attribute.value else { continue }
            let value = decodeCharacterReferences(rawValue)
            guard !value.isEmpty else { continue }

            if urlAttributes.contains(attribute.name), !isAllowedHTTPURL(value) {
                continue
            }
            if numericAttributes.contains(attribute.name), Int(value) == nil {
                continue
            }

            rendered.append("\(attribute.name)=\"\(escapeAttribute(value))\"")
        }

        return rendered
    }

    private static func isAllowedHTTPURL(_ value: String) -> Bool {
        guard let components = URLComponents(string: value),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              components.host?.isEmpty == false
        else {
            return false
        }
        return true
    }

    private static func escapeAttribute(_ value: String) -> String {
        let utf8 = value.utf8
        var output: [UInt8] = []
        output.reserveCapacity(utf8.count)

        for byte in utf8 {
            switch byte {
            case HTMLASCII.ampersand:
                output.append(contentsOf: "&amp;".utf8)
            case HTMLASCII.doubleQuote:
                output.append(contentsOf: "&quot;".utf8)
            case HTMLASCII.lessThan:
                output.append(contentsOf: "&lt;".utf8)
            case HTMLASCII.greaterThan:
                output.append(contentsOf: "&gt;".utf8)
            default:
                output.append(byte)
            }
        }

        return String(decoding: output, as: UTF8.self)
    }

    /// Decodes HTML character references in an attribute value exactly once, the
    /// way an HTML parser would, so validation and re-serialization operate on
    /// the value the renderer will actually see. `&amp;#38;` therefore becomes
    /// the literal text `&#38;`, while `&#38;` becomes `&`.
    ///
    /// Numeric references (decimal and hex, with or without the trailing `;`)
    /// follow the HTML numeric-reference rules. Named references require the
    /// trailing `;` and must be in `namedCharacterReferences`; anything else is
    /// kept as literal text and escaped on output.
    static func decodeCharacterReferences(_ value: String) -> String {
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

            let afterAmpersand = utf8.index(after: index)
            if let (replacement, next) = numericCharacterReference(in: utf8, from: afterAmpersand)
                ?? namedCharacterReference(in: utf8, from: afterAmpersand)
            {
                output.append(contentsOf: replacement.utf8)
                index = next
            } else {
                output.append(HTMLASCII.ampersand)
                index = afterAmpersand
            }
        }

        return String(decoding: output, as: UTF8.self)
    }

    private static func numericCharacterReference(
        in utf8: String.UTF8View,
        from start: String.Index
    ) -> (String, String.Index)? {
        guard start < utf8.endIndex, utf8[start] == HTMLASCII.hash else { return nil }
        var index = utf8.index(after: start)

        var radix: UInt32 = 10
        if index < utf8.endIndex, utf8[index] == 0x78 || utf8[index] == 0x58 { // 'x' or 'X'
            radix = 16
            index = utf8.index(after: index)
        }

        var value: UInt32 = 0
        var digitCount = 0
        while index < utf8.endIndex, let digit = digitValue(utf8[index], radix: radix) {
            // Saturate past the Unicode range; the value is replaced below anyway.
            if value <= 0x10FFFF {
                value = value * radix + digit
            }
            digitCount += 1
            index = utf8.index(after: index)
        }
        guard digitCount > 0 else { return nil }

        if index < utf8.endIndex, utf8[index] == HTMLASCII.semicolon {
            index = utf8.index(after: index)
        }
        return (String(numericReferenceScalar(for: value)), index)
    }

    private static func digitValue(_ byte: UInt8, radix: UInt32) -> UInt32? {
        if byte.isASCIIDigit {
            return UInt32(byte - 0x30)
        }
        guard radix == 16 else { return nil }
        if (0x41 ... 0x46).contains(byte) {
            return UInt32(byte - 0x41 + 10)
        }
        if (0x61 ... 0x66).contains(byte) {
            return UInt32(byte - 0x61 + 10)
        }
        return nil
    }

    /// HTML numeric character reference post-processing: NUL, surrogates and
    /// out-of-range values become U+FFFD; C1 controls use the Windows-1252 map.
    private static func numericReferenceScalar(for value: UInt32) -> Unicode.Scalar {
        let replacement: Unicode.Scalar = "\u{FFFD}"
        if value == 0 || value > 0x10FFFF || (0xD800 ... 0xDFFF).contains(value) {
            return replacement
        }
        if let mapped = windows1252C1Replacements[value] {
            return Unicode.Scalar(mapped) ?? replacement
        }
        return Unicode.Scalar(value) ?? replacement
    }

    private static let windows1252C1Replacements: [UInt32: UInt32] = [
        0x80: 0x20AC, 0x82: 0x201A, 0x83: 0x0192, 0x84: 0x201E, 0x85: 0x2026, 0x86: 0x2020,
        0x87: 0x2021, 0x88: 0x02C6, 0x89: 0x2030, 0x8A: 0x0160, 0x8B: 0x2039, 0x8C: 0x0152,
        0x8E: 0x017D, 0x91: 0x2018, 0x92: 0x2019, 0x93: 0x201C, 0x94: 0x201D, 0x95: 0x2022,
        0x96: 0x2013, 0x97: 0x2014, 0x98: 0x02DC, 0x99: 0x2122, 0x9A: 0x0161, 0x9B: 0x203A,
        0x9C: 0x0153, 0x9E: 0x017E, 0x9F: 0x0178
    ]

    private static let maxNamedReferenceLength = 32

    private static func namedCharacterReference(
        in utf8: String.UTF8View,
        from start: String.Index
    ) -> (String, String.Index)? {
        var index = start
        var length = 0
        while index < utf8.endIndex, utf8[index].isASCIILetter || utf8[index].isASCIIDigit {
            length += 1
            guard length <= maxNamedReferenceLength else { return nil }
            index = utf8.index(after: index)
        }
        guard length > 0, index < utf8.endIndex, utf8[index] == HTMLASCII.semicolon else { return nil }

        let name = String(decoding: utf8[start ..< index], as: UTF8.self)
        guard let replacement = namedCharacterReferences[name] else { return nil }
        return (replacement, utf8.index(after: index))
    }

    /// Standard HTML named references that are common in server-rendered
    /// attribute values (URL punctuation, quotes, typography). Unknown names stay
    /// literal, which keeps the decoder conservative.
    private static let namedCharacterReferences: [String: String] = [
        "amp": "&", "AMP": "&", "lt": "<", "LT": "<", "gt": ">", "GT": ">",
        "quot": "\"", "QUOT": "\"", "apos": "'", "nbsp": "\u{00A0}",
        "Tab": "\t", "NewLine": "\n", "excl": "!", "num": "#", "dollar": "$",
        "percnt": "%", "lpar": "(", "rpar": ")", "ast": "*", "plus": "+",
        "comma": ",", "period": ".", "sol": "/", "colon": ":", "semi": ";",
        "equals": "=", "quest": "?", "commat": "@", "lsqb": "[", "lbrack": "[",
        "bsol": "\\", "rsqb": "]", "rbrack": "]", "Hat": "^", "lowbar": "_",
        "grave": "`", "lcub": "{", "lbrace": "{", "verbar": "|", "vert": "|",
        "rcub": "}", "rbrace": "}", "tilde": "\u{02DC}",
        "copy": "\u{00A9}", "reg": "\u{00AE}", "trade": "\u{2122}", "hellip": "\u{2026}",
        "mdash": "\u{2014}", "ndash": "\u{2013}", "lsquo": "\u{2018}", "rsquo": "\u{2019}",
        "ldquo": "\u{201C}", "rdquo": "\u{201D}", "laquo": "\u{00AB}", "raquo": "\u{00BB}",
        "middot": "\u{00B7}", "bull": "\u{2022}", "times": "\u{00D7}", "divide": "\u{00F7}",
        "deg": "\u{00B0}", "shy": "\u{00AD}", "zwnj": "\u{200C}", "zwj": "\u{200D}",
        "lrm": "\u{200E}", "rlm": "\u{200F}"
    ]

    private static func indexAfterDiscardedElement(
        named name: String,
        in html: String,
        from start: String.Index,
        metrics: inout WorkMetrics
    ) -> String.Index {
        HTMLRawTextScanner.indexAfterClosingTag(
            named: name,
            in: html,
            from: start,
            visitCount: &metrics.tagEndVisits
        ) ?? html.utf8.endIndex
    }

    private static func skipWhitespace(
        in utf8: String.UTF8View,
        index: inout String.Index,
        end: String.Index
    ) {
        while index < end, utf8[index].isHTMLWhitespace {
            index = utf8.index(after: index)
        }
    }
}
