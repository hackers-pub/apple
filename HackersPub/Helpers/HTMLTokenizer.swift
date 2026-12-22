import Foundation

// MARK: - HTMLToken

enum HTMLToken: Equatable {
    case text(String)
    case entity(raw: String, decoded: String)
    case openTag(raw: String, name: String)
    case closeTag(raw: String, name: String)
    case voidTag(raw: String, name: String)
    case unsafeContent(raw: String, name: String)
}

// MARK: - HTMLTokenizer

/// A lightweight, non-recursive HTML tokenizer.
enum HTMLTokenizer {
    private static let maxUnsafeTagNameBytes = 6 // "script"

    /// Counts bounded scanning work so tests can assert linear behaviour
    /// without relying on wall-clock timing.
    struct WorkMetrics {
        /// Bytes examined while searching for a processing-instruction `?>`
        /// terminator.
        var processingInstructionTerminatorBytes = 0
        /// Bytes and memo entries visited while searching for tag ends.
        var tagEndVisits = 0
    }

    /// Per-document memo for ignored-markup terminators. Once `?>` is known to
    /// be absent from some offset onward, it is absent from every later offset,
    /// so repeated unterminated `<?` sequences never rescan the suffix.
    private struct IgnoredMarkupScanState {
        var processingInstructionTerminatorAbsentFrom: String.Index?
        var metrics = WorkMetrics()
    }

    static func tokenize(_ html: String) -> [HTMLToken] {
        var metrics = WorkMetrics()
        return tokenize(html, metrics: &metrics)
    }

    static func tokenize(_ html: String, metrics: inout WorkMetrics) -> [HTMLToken] {
        let utf8 = html.utf8
        var items: [HTMLToken] = []
        var cursor = utf8.startIndex
        var tagEndScanner = HTMLUTF8TagEndScanner(utf8: utf8)
        var ignoredMarkupState = IgnoredMarkupScanState(metrics: metrics)
        defer {
            metrics = ignoredMarkupState.metrics
            metrics.tagEndVisits += tagEndScanner.visitCount
        }

        while cursor < utf8.endIndex {
            switch utf8[cursor] {
            case HTMLASCII.lessThan:
                if consumeIgnoredMarkup(
                    utf8: utf8,
                    cursor: &cursor,
                    tagEndScanner: &tagEndScanner,
                    state: &ignoredMarkupState
                ) {
                    continue
                }

                if let token = consumeTag(utf8: utf8, cursor: &cursor, tagEndScanner: &tagEndScanner) {
                    items.append(token)
                    consumeUnsafeBlock(
                        after: token,
                        utf8: utf8,
                        cursor: &cursor,
                        tagEndScanner: &tagEndScanner,
                        items: &items
                    )
                } else if consumeUnterminatedUnsafeMarkup(utf8: utf8, cursor: &cursor) {
                    continue
                } else {
                    items.append(.text("<"))
                    cursor = utf8.index(after: cursor)
                }
            case HTMLASCII.ampersand:
                items.append(consumeEntity(utf8: utf8, cursor: &cursor))
            default:
                let text = consumePlainText(utf8: utf8, cursor: &cursor)
                if !text.isEmpty {
                    items.append(.text(text))
                }
            }
        }

        return items
    }

    /// After an open tag for an unsafe element (script/style), consume all
    /// content up to and including the matching close tag.
    private static func consumeUnsafeBlock(
        after token: HTMLToken,
        utf8: String.UTF8View,
        cursor: inout String.Index,
        tagEndScanner: inout HTMLUTF8TagEndScanner,
        items: inout [HTMLToken]
    ) {
        guard case let .openTag(_, name) = token else { return }
        let lowerName = name.lowercased()
        guard HTMLConstants.unsafeTags.contains(lowerName) else { return }

        let contentStart = cursor
        while cursor < utf8.endIndex {
            if utf8[cursor] == HTMLASCII.lessThan,
               let afterNameIdx = closingUnsafeTagNameEnd(named: lowerName, in: utf8, at: cursor)
            {
                if afterNameIdx < utf8.endIndex {
                    let afterByte = utf8[afterNameIdx]
                    guard afterByte == HTMLASCII.greaterThan
                        || afterByte == HTMLASCII.slash
                        || afterByte.isHTMLWhitespace
                    else {
                        cursor = utf8.index(after: cursor)
                        continue
                    }
                }

                let content = String(decoding: utf8[contentStart ..< cursor], as: UTF8.self)
                items.append(.unsafeContent(raw: content, name: name))
                if let closeToken = consumeTag(utf8: utf8, cursor: &cursor, tagEndScanner: &tagEndScanner) {
                    items.append(closeToken)
                } else {
                    cursor = utf8.endIndex
                }
                return
            }
            cursor = utf8.index(after: cursor)
        }

        let content = String(decoding: utf8[contentStart ..< cursor], as: UTF8.self)
        items.append(.unsafeContent(raw: content, name: name))
    }

    private static func closingUnsafeTagNameEnd(
        named lowerName: String,
        in utf8: String.UTF8View,
        at start: String.Index
    ) -> String.Index? {
        var index = utf8.index(after: start)
        guard index < utf8.endIndex, utf8[index] == HTMLASCII.slash else { return nil }
        index = utf8.index(after: index)

        for expectedByte in lowerName.utf8 {
            guard index < utf8.endIndex, utf8[index].lowercasedASCII == expectedByte else {
                return nil
            }
            index = utf8.index(after: index)
        }
        return index
    }

    /// Consume markup which is deliberately ignored by this lightweight parser.
    /// It remains opaque so delimiters inside it cannot be re-tokenized as HTML.
    private static func consumeIgnoredMarkup(
        utf8: String.UTF8View,
        cursor: inout String.Index,
        tagEndScanner: inout HTMLUTF8TagEndScanner,
        state: inout IgnoredMarkupScanState
    ) -> Bool {
        let start = cursor

        if HTMLUTF8Scanner.hasPrefix("<!--", in: utf8, at: start) {
            cursor = HTMLUTF8Scanner.indexAfter("-->", in: utf8, from: start) ?? utf8.endIndex
            return true
        }

        if HTMLUTF8Scanner.hasPrefix("<![CDATA[", in: utf8, at: start, caseInsensitive: true) {
            let searchStart = utf8.index(start, offsetBy: 9)
            cursor = HTMLUTF8Scanner.indexAfter("]]>", in: utf8, from: searchStart) ?? utf8.endIndex
            return true
        }

        if HTMLUTF8Scanner.hasPrefix("<?", in: utf8, at: start) {
            let afterPrefix = utf8.index(start, offsetBy: 2)
            if let end = processingInstructionEnd(in: utf8, from: afterPrefix, state: &state) {
                cursor = end
            } else if let gtIndex = tagEndScanner.tagEnd(from: afterPrefix) {
                cursor = utf8.index(after: gtIndex)
            } else {
                cursor = utf8.endIndex
            }
            return true
        }

        if HTMLUTF8Scanner.hasPrefix("<!", in: utf8, at: start) {
            let afterPrefix = utf8.index(start, offsetBy: 2)
            if let gtIndex = tagEndScanner.tagEnd(from: afterPrefix) {
                cursor = utf8.index(after: gtIndex)
            } else {
                cursor = utf8.endIndex
            }
            return true
        }

        return false
    }

    private static func processingInstructionEnd(
        in utf8: String.UTF8View,
        from searchStart: String.Index,
        state: inout IgnoredMarkupScanState
    ) -> String.Index? {
        if let absentFrom = state.processingInstructionTerminatorAbsentFrom, searchStart >= absentFrom {
            return nil
        }

        let end = HTMLUTF8Scanner.indexAfter("?>", in: utf8, from: searchStart)
        state.metrics.processingInstructionTerminatorBytes += utf8.distance(
            from: searchStart,
            to: end ?? utf8.endIndex
        )
        if end == nil {
            state.processingInstructionTerminatorAbsentFrom = searchStart
        }
        return end
    }

    /// If an unsafe tag starts but never reaches a closing `>`, dropping the
    /// remainder is safer than returning a raw script/style-looking fragment.
    private static func consumeUnterminatedUnsafeMarkup(
        utf8: String.UTF8View,
        cursor: inout String.Index
    ) -> Bool {
        var probe = utf8.index(after: cursor)
        if probe < utf8.endIndex, utf8[probe] == HTMLASCII.slash {
            probe = utf8.index(after: probe)
        }

        let nameStart = probe
        guard probe < utf8.endIndex, utf8[probe].isASCIILetter else { return false }

        var nameLength = 0
        while probe < utf8.endIndex, !utf8[probe].isTokenizerTagNameDelimiter {
            nameLength += 1
            if nameLength > maxUnsafeTagNameBytes {
                return false
            }
            probe = utf8.index(after: probe)
        }

        let name = HTMLUTF8Scanner.lowercasedASCIIString(in: utf8, from: nameStart, to: probe)
        guard HTMLConstants.unsafeTags.contains(name) else { return false }
        guard probe == utf8.endIndex
            || utf8[probe].isHTMLWhitespace
            || utf8[probe] == HTMLASCII.slash
        else {
            return false
        }

        cursor = utf8.endIndex
        return true
    }
}

// MARK: - Tokenizer: Plain Text

private extension HTMLTokenizer {
    static func consumePlainText(utf8: String.UTF8View, cursor: inout String.Index) -> String {
        let start = cursor
        while cursor < utf8.endIndex,
              utf8[cursor] != HTMLASCII.lessThan,
              utf8[cursor] != HTMLASCII.ampersand
        {
            cursor = utf8.index(after: cursor)
        }
        return String(decoding: utf8[start ..< cursor], as: UTF8.self)
    }
}

// MARK: - Tokenizer: Entity

private extension HTMLTokenizer {
    static func consumeEntity(utf8: String.UTF8View, cursor: inout String.Index) -> HTMLToken {
        let start = cursor
        var probe = utf8.index(after: cursor)
        var length = 0
        let maxEntityLength = 32

        while probe < utf8.endIndex, utf8[probe] != HTMLASCII.semicolon {
            let byte = utf8[probe]
            if byte == HTMLASCII.lessThan
                || byte == HTMLASCII.ampersand
                || byte == HTMLASCII.space
                || length >= maxEntityLength
            {
                break
            }
            probe = utf8.index(after: probe)
            length += 1
        }

        if probe < utf8.endIndex, utf8[probe] == HTMLASCII.semicolon {
            probe = utf8.index(after: probe)
            let raw = String(decoding: utf8[start ..< probe], as: UTF8.self)
            let decoded = decodeEntity(raw)
            cursor = probe
            return .entity(raw: raw, decoded: decoded)
        }

        cursor = utf8.index(after: start)
        return .text("&")
    }

    static func decodeEntity(_ raw: String) -> String {
        if let scalar = decodeNumericEntity(raw) {
            return String(scalar)
        }
        return namedEntities[raw] ?? raw
    }

    static func decodeNumericEntity(_ raw: String) -> Unicode.Scalar? {
        let utf8 = raw.utf8
        guard utf8.count >= 4 else { return nil }
        var index = utf8.startIndex
        guard utf8[index] == HTMLASCII.ampersand else { return nil }
        index = utf8.index(after: index)
        guard utf8[index] == HTMLASCII.hash else { return nil }
        index = utf8.index(after: index)

        let endIndex = utf8.index(before: utf8.endIndex)
        guard utf8[endIndex] == HTMLASCII.semicolon, index < endIndex else { return nil }

        let isHex = utf8[index] == 0x78 || utf8[index] == 0x58 // 'x' or 'X'
        if isHex {
            index = utf8.index(after: index)
            guard index < endIndex else { return nil }
            return parseCodePoint(in: utf8, from: index, to: endIndex, radix: 16)
        }
        return parseCodePoint(in: utf8, from: index, to: endIndex, radix: 10)
    }

    static func parseCodePoint(
        in utf8: String.UTF8View,
        from start: String.Index,
        to end: String.Index,
        radix: UInt32
    ) -> Unicode.Scalar? {
        var value: UInt32 = 0
        var index = start

        while index < end {
            let byte = utf8[index]
            let digit: UInt32
            if byte.isASCIIDigit {
                digit = UInt32(byte - 0x30)
            } else if radix == 16, (0x41 ... 0x46).contains(byte) {
                digit = UInt32(byte - 0x41 + 10)
            } else if radix == 16, (0x61 ... 0x66).contains(byte) {
                digit = UInt32(byte - 0x61 + 10)
            } else {
                return nil
            }

            let (multiplied, mulOverflow) = value.multipliedReportingOverflow(by: radix)
            let (added, addOverflow) = multiplied.addingReportingOverflow(digit)
            guard !mulOverflow, !addOverflow else { return nil }
            value = added
            index = utf8.index(after: index)
        }

        return Unicode.Scalar(value)
    }

    static let namedEntities: [String: String] = [
        "&amp;": "&",
        "&lt;": "<",
        "&gt;": ">",
        "&quot;": "\"",
        "&apos;": "'",
        "&nbsp;": "\u{00A0}"
    ]
}

// MARK: - Tokenizer: Tag

private extension HTMLTokenizer {
    static func consumeTag(
        utf8: String.UTF8View,
        cursor: inout String.Index,
        tagEndScanner: inout HTMLUTF8TagEndScanner
    ) -> HTMLToken? {
        let start = cursor
        guard start < utf8.endIndex, utf8[start] == HTMLASCII.lessThan else { return nil }

        let afterLT = utf8.index(after: start)
        guard afterLT < utf8.endIndex else { return nil }

        let isClose: Bool
        let nameStart: String.Index
        if utf8[afterLT] == HTMLASCII.slash {
            isClose = true
            nameStart = utf8.index(after: afterLT)
        } else {
            isClose = false
            nameStart = afterLT
        }

        // Validate tag-start prefix in O(1) before scanning for '>'.
        guard nameStart < utf8.endIndex, utf8[nameStart].isASCIILetter else {
            return nil
        }

        guard let gtIndex = tagEndScanner.tagEnd(from: afterLT) else {
            return nil
        }

        var nameEnd = nameStart
        while nameEnd < gtIndex, !utf8[nameEnd].isTokenizerTagNameDelimiter {
            nameEnd = utf8.index(after: nameEnd)
        }
        guard nameEnd > nameStart else { return nil }

        let tagAfter = utf8.index(after: gtIndex)
        let name = String(decoding: utf8[nameStart ..< nameEnd], as: UTF8.self)
        let raw = String(decoding: utf8[start ..< tagAfter], as: UTF8.self)

        cursor = tagAfter

        if isClose {
            return .closeTag(raw: raw, name: name)
        }

        let lowerName = HTMLUTF8Scanner.lowercasedASCIIString(in: utf8, from: nameStart, to: nameEnd)
        let isSelfClosing = gtIndex > afterLT && utf8[utf8.index(before: gtIndex)] == HTMLASCII.slash
        if isSelfClosing || HTMLConstants.voidTags.contains(lowerName) {
            return .voidTag(raw: raw, name: name)
        }

        return .openTag(raw: raw, name: name)
    }
}

// MARK: - Constants

enum HTMLConstants {
    static let voidTags: Set<String> = [
        "area", "base", "br", "col", "embed", "hr", "img", "input",
        "link", "meta", "param", "source", "track", "wbr"
    ]

    static let unsafeTags: Set<String> = ["script", "style"]

    static let omitCloseTags: Set<String> = ["img", "br"]
}
