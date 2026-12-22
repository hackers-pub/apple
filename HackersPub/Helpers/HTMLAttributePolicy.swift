import Foundation

/// Checks attribute values that are neither URLs nor plain numbers.
enum HTMLAttributePolicy {
    /// The element that wraps every rendered document.
    static let contentRootID = "content-root"

    static let mathTags: Set<String> = [
        "math", "mfrac", "mi", "mmultiscripts", "mn", "mo", "mover", "mpadded", "mphantom", "mprescripts",
        "mroot", "mrow", "ms", "mspace", "msqrt", "mstyle", "msub", "msubsup", "msup", "mtable", "mtd",
        "mtext", "mtr", "munder", "munderover", "semantics"
    ]

    static let mathAttributes: [String: Set<String>] = [
        "math": ["display"],
        "mfrac": ["linethickness"],
        "mi": ["mathvariant"],
        "mn": ["mathvariant"],
        "mo": ["fence", "lspace", "rspace", "stretchy"],
        "mover": ["accent"],
        "mpadded": ["depth", "height", "lspace", "voffset", "width"],
        "mspace": ["depth", "height", "width"],
        "mstyle": ["displaystyle", "scriptlevel"],
        "mtable": ["columnalign", "columnlines", "columnspacing", "rowalign", "rowlines", "rowspacing"],
        "mtd": ["columnalign", "rowalign"],
        "mtext": ["mathvariant"],
        "mtr": ["columnalign", "rowalign"],
        "munder": ["accentunder"],
        "munderover": ["accent", "accentunder"]
    ]

    /// MathML values are keywords, numbers and lengths. Nothing that could form
    /// a URL, a function or a declaration passes.
    static func isMathValue(_ value: String) -> Bool {
        let bytes = value.utf8
        return (1 ... 64).contains(bytes.count) && bytes.allSatisfy {
            $0.isASCIILetter || $0.isASCIIDigit || " .-+%".utf8.contains($0)
        }
    }

    /// A BCP 47 language tag, by shape.
    static func isLanguageTag(_ value: String) -> Bool {
        let subtags = value.split(separator: "-", omittingEmptySubsequences: false)
        guard value.utf8.count <= 35, let primary = subtags.first else { return false }
        return (2 ... 8).contains(primary.utf8.count) && primary.utf8.allSatisfy(\.isASCIILetter)
            && subtags.dropFirst().allSatisfy { subtag in
                (1 ... 8).contains(subtag.utf8.count)
                    && subtag.utf8.allSatisfy { $0.isASCIILetter || $0.isASCIIDigit }
            }
    }

    static func isDirection(_ value: String) -> Bool {
        ["ltr", "rtl", "auto"].contains(value.lowercased())
    }

    static func isElementID(_ value: String) -> Bool {
        (1 ... 256).contains(value.utf8.count)
            && value.caseInsensitiveCompare(contentRootID) != .orderedSame
            && !value.unicodeScalars.contains { $0.properties.isWhitespace || $0.properties.generalCategory == .control }
    }

    /// A link to an element of the same document, such as a footnote.
    static func isFragmentLink(_ value: String) -> Bool {
        value.hasPrefix("#") && isElementID(String(value.dropFirst()))
    }
}
