import Foundation

/// Fast, non-WebKit text used while the rich attributed renderer is preparing.
/// It deliberately ignores comments and executable/style blocks instead of
/// attempting to fully parse or render remote HTML on the initial layout pass.
enum HTMLVisibleTextFallback {
    struct ScanResult {
        let text: String
        let unsafeTagPrefixCharactersInspected: Int
        /// Bytes and memo entries visited while searching for tag ends and for
        /// the closing tag of script and style blocks.
        let tagEndVisits: Int
    }

    static func text(from html: String) -> String {
        scan(html).text
    }

    static func scan(_ html: String) -> ScanResult {
        let utf8 = html.utf8
        var outputBytes: [UInt8] = []
        outputBytes.reserveCapacity(utf8.count)
        var index = utf8.startIndex
        var tagEndScanner = HTMLUTF8TagEndScanner(utf8: utf8)
        var unsafeTagPrefixCharactersInspected = 0
        var rawTextVisits = 0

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
                appendSeparator(to: &outputBytes)
                continue
            }

            if let unsafeName = unsafeTagName(
                in: utf8,
                from: index,
                charactersInspected: &unsafeTagPrefixCharactersInspected
            ) {
                index = afterUnsafeBlock(
                    named: unsafeName,
                    in: html,
                    from: index,
                    tagEndScanner: &tagEndScanner,
                    rawTextVisits: &rawTextVisits
                )
                appendSeparator(to: &outputBytes)
                continue
            }

            let afterLT = utf8.index(after: index)
            guard isValidTagStart(in: utf8, after: afterLT),
                  let end = tagEndScanner.tagEnd(from: afterLT)
            else {
                outputBytes.append(HTMLASCII.lessThan)
                index = afterLT
                continue
            }

            index = utf8.index(after: end)
            appendSeparator(to: &outputBytes)
        }

        let decoded = decodeCommonEntities(in: outputBytes)
        let text = decoded.unicodeScalars
            .split { $0.properties.isWhitespace }
            .map(String.init)
            .joined(separator: " ")
        return ScanResult(
            text: text,
            unsafeTagPrefixCharactersInspected: unsafeTagPrefixCharactersInspected,
            tagEndVisits: tagEndScanner.visitCount + rawTextVisits
        )
    }

    private static func isValidTagStart(
        in utf8: String.UTF8View,
        after afterLT: String.Index
    ) -> Bool {
        guard afterLT < utf8.endIndex else { return false }
        let byte = utf8[afterLT]

        if byte.isASCIILetter || byte == HTMLASCII.exclamation || byte == HTMLASCII.question {
            return true
        }

        if byte == HTMLASCII.slash {
            let nameStart = utf8.index(after: afterLT)
            return nameStart < utf8.endIndex && utf8[nameStart].isASCIILetter
        }

        return false
    }

    private static func unsafeTagName(
        in utf8: String.UTF8View,
        from start: String.Index,
        charactersInspected: inout Int
    ) -> String? {
        if hasASCIIName(
            "script",
            in: utf8,
            after: start,
            charactersInspected: &charactersInspected
        ) {
            return "script"
        }
        if hasASCIIName(
            "style",
            in: utf8,
            after: start,
            charactersInspected: &charactersInspected
        ) {
            return "style"
        }
        return nil
    }

    private static func hasASCIIName(
        _ name: StaticString,
        in utf8: String.UTF8View,
        after tagStart: String.Index,
        charactersInspected: inout Int
    ) -> Bool {
        name.withUTF8Buffer { buffer in
            var index = utf8.index(after: tagStart)

            for expected in buffer {
                guard index < utf8.endIndex else { return false }
                charactersInspected += 1
                guard utf8[index].lowercasedASCII == expected else { return false }
                index = utf8.index(after: index)
            }

            guard index < utf8.endIndex else { return true }
            charactersInspected += 1
            let boundary = utf8[index]
            return boundary.isHTMLWhitespace
                || boundary == HTMLASCII.greaterThan
                || boundary == HTMLASCII.slash
        }
    }

    private static func afterUnsafeBlock(
        named name: String,
        in html: String,
        from start: String.Index,
        tagEndScanner: inout HTMLUTF8TagEndScanner,
        rawTextVisits: inout Int
    ) -> String.Index {
        let utf8 = html.utf8
        guard let openingEnd = tagEndScanner.tagEnd(from: utf8.index(after: start)) else {
            return utf8.endIndex
        }
        let contentStart = utf8.index(after: openingEnd)
        return HTMLRawTextScanner.indexAfterClosingTag(
            named: name,
            in: html,
            from: contentStart,
            visitCount: &rawTextVisits
        ) ?? utf8.endIndex
    }

    private static func appendSeparator(to outputBytes: inout [UInt8]) {
        guard outputBytes.last?.isHTMLWhitespace != true else { return }
        outputBytes.append(HTMLASCII.space)
    }

    private static func decodeCommonEntities(in bytes: [UInt8]) -> String {
        let raw = String(decoding: bytes, as: UTF8.self)
        let utf8 = raw.utf8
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

            if let (replacement, advanceBy) = matchedCommonEntity(in: utf8, at: index) {
                output.append(replacement)
                index = utf8.index(index, offsetBy: advanceBy)
            } else {
                output.append(HTMLASCII.ampersand)
                index = utf8.index(after: index)
            }
        }

        return String(decoding: output, as: UTF8.self)
    }

    private static func matchedCommonEntity(
        in utf8: String.UTF8View,
        at index: String.Index
    ) -> (byte: UInt8, count: Int)? {
        if HTMLUTF8Scanner.hasPrefix("&nbsp;", in: utf8, at: index) {
            return (HTMLASCII.space, 6)
        }
        if HTMLUTF8Scanner.hasPrefix("&amp;", in: utf8, at: index) {
            return (HTMLASCII.ampersand, 5)
        }
        if HTMLUTF8Scanner.hasPrefix("&lt;", in: utf8, at: index) {
            return (HTMLASCII.lessThan, 4)
        }
        if HTMLUTF8Scanner.hasPrefix("&gt;", in: utf8, at: index) {
            return (HTMLASCII.greaterThan, 4)
        }
        if HTMLUTF8Scanner.hasPrefix("&quot;", in: utf8, at: index) {
            return (HTMLASCII.doubleQuote, 6)
        }
        if HTMLUTF8Scanner.hasPrefix("&apos;", in: utf8, at: index) {
            return (HTMLASCII.singleQuote, 6)
        }
        return nil
    }
}
