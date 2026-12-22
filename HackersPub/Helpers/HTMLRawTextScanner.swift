import Foundation

enum HTMLASCII {
    static let tab: UInt8 = 0x09
    static let lineFeed: UInt8 = 0x0A
    static let formFeed: UInt8 = 0x0C
    static let carriageReturn: UInt8 = 0x0D
    static let space: UInt8 = 0x20
    static let exclamation: UInt8 = 0x21
    static let doubleQuote: UInt8 = 0x22
    static let hash: UInt8 = 0x23
    static let percent: UInt8 = 0x25
    static let ampersand: UInt8 = 0x26
    static let singleQuote: UInt8 = 0x27
    static let hyphen: UInt8 = 0x2D
    static let slash: UInt8 = 0x2F
    static let colon: UInt8 = 0x3A
    static let semicolon: UInt8 = 0x3B
    static let lessThan: UInt8 = 0x3C
    static let equals: UInt8 = 0x3D
    static let greaterThan: UInt8 = 0x3E
    static let question: UInt8 = 0x3F
    static let underscore: UInt8 = 0x5F
    static let backtick: UInt8 = 0x60
}

extension UInt8 {
    var isASCIILetter: Bool {
        (0x41 ... 0x5A).contains(self) || (0x61 ... 0x7A).contains(self)
    }

    var isASCIIDigit: Bool {
        (0x30 ... 0x39).contains(self)
    }

    var isASCIIHexDigit: Bool {
        isASCIIDigit || (0x41 ... 0x46).contains(self) || (0x61 ... 0x66).contains(self)
    }

    var lowercasedASCII: UInt8 {
        (0x41 ... 0x5A).contains(self) ? self + 32 : self
    }

    var isHTMLWhitespace: Bool {
        self == HTMLASCII.tab
            || self == HTMLASCII.lineFeed
            || self == HTMLASCII.formFeed
            || self == HTMLASCII.carriageReturn
            || self == HTMLASCII.space
    }

    var isHTMLTagNameByte: Bool {
        isASCIILetter || isASCIIDigit || self == HTMLASCII.colon || self == HTMLASCII.hyphen
    }

    var isHTMLAttributeNameByte: Bool {
        isHTMLTagNameByte || self == HTMLASCII.underscore
    }

    var isHTMLUnquotedAttributeValueDelimiter: Bool {
        isHTMLWhitespace
            || self == HTMLASCII.doubleQuote
            || self == HTMLASCII.singleQuote
            || self == HTMLASCII.backtick
            || self == HTMLASCII.equals
            || self == HTMLASCII.lessThan
            || self == HTMLASCII.greaterThan
    }

    var isTokenizerTagNameDelimiter: Bool {
        isHTMLWhitespace || self == HTMLASCII.slash || self == HTMLASCII.greaterThan
    }
}

enum HTMLUTF8Scanner {
    static func hasPrefix(
        _ pattern: StaticString,
        in utf8: String.UTF8View,
        at start: String.Index,
        caseInsensitive: Bool = false
    ) -> Bool {
        pattern.withUTF8Buffer { buffer in
            var index = start
            for expected in buffer {
                guard index < utf8.endIndex else { return false }
                let actual = utf8[index]
                if caseInsensitive {
                    guard actual.lowercasedASCII == expected.lowercasedASCII else { return false }
                } else {
                    guard actual == expected else { return false }
                }
                index = utf8.index(after: index)
            }
            return true
        }
    }

    static func indexAfter(
        _ pattern: StaticString,
        in utf8: String.UTF8View,
        from start: String.Index
    ) -> String.Index? {
        pattern.withUTF8Buffer { buffer in
            guard let firstByte = buffer.first else { return start }
            var searchIndex = start

            while searchIndex < utf8.endIndex {
                guard let matchStart = utf8[searchIndex...].firstIndex(of: firstByte) else {
                    return nil
                }

                var candidate = utf8.index(after: matchStart)
                var matched = true
                for offset in 1 ..< buffer.count {
                    guard candidate < utf8.endIndex, utf8[candidate] == buffer[offset] else {
                        matched = false
                        break
                    }
                    candidate = utf8.index(after: candidate)
                }

                if matched {
                    return candidate
                }
                searchIndex = utf8.index(after: matchStart)
            }

            return nil
        }
    }

    static func lowercasedASCIIString(
        in utf8: String.UTF8View,
        from start: String.Index,
        to end: String.Index
    ) -> String {
        var bytes: [UInt8] = []
        var index = start
        while index < end {
            bytes.append(utf8[index].lowercasedASCII)
            index = utf8.index(after: index)
        }
        return String(decoding: bytes, as: UTF8.self)
    }
}

/// Linear-time tag-end (`>`) scanner over UTF-8 bytes that respects single- and
/// double-quoted attribute values. Normal tags scan forward with zero extra
/// allocations; on the first failed scan, lazily memoizes the remaining suffix
/// so adversarial unclosed tags or quotes cannot degrade into quadratic time.
struct HTMLUTF8TagEndScanner {
    private struct Run {
        let start: String.Index
        let tagEnd: String.Index?
    }

    private let utf8: String.UTF8View
    private var noGreaterThanFrom: String.Index?
    private var memoizedRuns: [Run]?
    private var runCursor = 0
    /// Bytes and memo entries visited so far, so tests can assert linear work
    /// without relying on wall-clock timing.
    private(set) var visitCount = 0

    init(utf8: String.UTF8View) {
        self.utf8 = utf8
    }

    mutating func tagEnd(from scanStart: String.Index) -> String.Index? {
        guard scanStart < utf8.endIndex else { return nil }

        if let noGreaterThanFrom, scanStart >= noGreaterThanFrom {
            return nil
        }

        if let runs = memoizedRuns,
           let firstStart = runs.first?.start,
           scanStart >= firstStart
        {
            return lookupMemoizedTagEnd(at: scanStart, in: runs)
        }

        var index = scanStart
        var quote: UInt8?
        var sawGreaterThan = false

        while index < utf8.endIndex {
            visitCount += 1
            let byte = utf8[index]
            if let activeQuote = quote {
                if byte == activeQuote {
                    quote = nil
                } else if byte == HTMLASCII.greaterThan {
                    sawGreaterThan = true
                }
            } else if byte == HTMLASCII.doubleQuote || byte == HTMLASCII.singleQuote {
                quote = byte
            } else if byte == HTMLASCII.greaterThan {
                return index
            }
            index = utf8.index(after: index)
        }

        if !sawGreaterThan {
            noGreaterThanFrom = scanStart
            return nil
        }

        let runs = buildMemoizedRuns(from: scanStart)
        memoizedRuns = runs
        runCursor = 0
        return lookupMemoizedTagEnd(at: scanStart, in: runs)
    }

    private mutating func buildMemoizedRuns(from minIndex: String.Index) -> [Run] {
        var unquotedEnd: String.Index?
        var doubleQuotedEnd: String.Index?
        var singleQuotedEnd: String.Index?
        var runs: [Run] = []

        var index = utf8.endIndex
        while index > minIndex {
            visitCount += 1
            let previous = utf8.index(before: index)
            let byte = utf8[previous]
            let previousUnquotedEnd = unquotedEnd

            switch byte {
            case HTMLASCII.greaterThan:
                unquotedEnd = previous
            case HTMLASCII.doubleQuote:
                swap(&unquotedEnd, &doubleQuotedEnd)
            case HTMLASCII.singleQuote:
                swap(&unquotedEnd, &singleQuotedEnd)
            default:
                break
            }

            if unquotedEnd != previousUnquotedEnd {
                runs.append(Run(start: index, tagEnd: previousUnquotedEnd))
            }
            index = previous
        }

        runs.append(Run(start: minIndex, tagEnd: unquotedEnd))
        runs.reverse()
        return runs
    }

    private mutating func lookupMemoizedTagEnd(
        at scanStart: String.Index,
        in runs: [Run]
    ) -> String.Index? {
        guard !runs.isEmpty else { return nil }
        if scanStart < runs[runCursor].start {
            runCursor = 0
        }
        while runCursor + 1 < runs.count, runs[runCursor + 1].start <= scanStart {
            runCursor += 1
            visitCount += 1
        }
        return runs[runCursor].tagEnd
    }
}

enum HTMLRawTextScanner {
    static func indexAfterClosingTag(
        named name: String,
        in html: String,
        from start: String.Index
    ) -> String.Index? {
        var visitCount = 0
        return indexAfterClosingTag(named: name, in: html, from: start, visitCount: &visitCount)
    }

    /// Adds the bytes visited while searching to `visitCount`.
    static func indexAfterClosingTag(
        named name: String,
        in html: String,
        from start: String.Index,
        visitCount: inout Int
    ) -> String.Index? {
        let utf8 = html.utf8
        var searchIndex = start

        while searchIndex < utf8.endIndex {
            let candidate = utf8[searchIndex...].firstIndex(of: HTMLASCII.lessThan)
            visitCount += utf8.distance(from: searchIndex, to: candidate ?? utf8.endIndex)
            guard let candidate else { break }

            if let boundaryIndex = closingTagBoundaryIndex(named: name, in: utf8, at: candidate) {
                let tagEnd = utf8[boundaryIndex...].firstIndex(of: HTMLASCII.greaterThan)
                visitCount += utf8.distance(from: boundaryIndex, to: tagEnd ?? utf8.endIndex)
                return tagEnd.map { utf8.index(after: $0) }
            }

            searchIndex = utf8.index(after: candidate)
        }

        return nil
    }

    private static func closingTagBoundaryIndex(
        named name: String,
        in utf8: String.UTF8View,
        at candidate: String.Index
    ) -> String.Index? {
        var index = utf8.index(after: candidate)
        guard index < utf8.endIndex, utf8[index] == HTMLASCII.slash else { return nil }
        index = utf8.index(after: index)

        for expectedByte in name.utf8 {
            guard index < utf8.endIndex,
                  utf8[index].lowercasedASCII == expectedByte.lowercasedASCII
            else {
                return nil
            }
            index = utf8.index(after: index)
        }

        guard index < utf8.endIndex else { return nil }
        let boundary = utf8[index]
        guard boundary == HTMLASCII.greaterThan
            || boundary == HTMLASCII.slash
            || boundary.isHTMLWhitespace
        else {
            return nil
        }
        return index
    }
}
