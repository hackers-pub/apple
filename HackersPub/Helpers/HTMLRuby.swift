import CoreText
import UIKit

/// Readings above words, such as `<ruby>漢字<rt>かんじ</rt></ruby>`.
///
/// Importing HTML into an attributed string would run the reading into the word. A `UILabel` can draw it
/// above the word instead. Elsewhere it follows the word in brackets.
enum HTMLRuby {
    // Private-use characters that mark a word and its reading while the markup is imported.
    private static let wordStart = "\u{E0F1}"
    private static let readingStart = "\u{E0F2}"
    private static let pairEnd = "\u{E0F3}"
    private static let pair = try? NSRegularExpression(
        pattern: "\u{E0F1}([^\u{E0F1}-\u{E0F3}]*)\u{E0F2}([^\u{E0F1}-\u{E0F3}]*)\u{E0F3}"
    )

    static let attribute = NSAttributedString.Key(kCTRubyAnnotationAttributeName as String)
    /// The size of a reading, relative to the word.
    private static let sizeFactor = 0.5

    /// Replaces the ruby elements by marked text for `annotated(_:)`.
    static func marked(_ html: String) -> String {
        rewrite(html) { word, reading in wordStart + word + readingStart + reading + pairEnd }
    }

    /// Replaces the ruby elements by words with their reading in brackets.
    static func bracketed(_ html: String) -> String {
        rewrite(html) { word, reading in "\(word)(\(reading))" }
    }

    /// Turns the marks that `marked(_:)` left into readings that a label draws above the words.
    static func annotated(_ text: NSAttributedString) -> NSAttributedString {
        guard text.string.contains(wordStart), let pair else { return text }
        let result = NSMutableAttributedString(attributedString: text)
        let matches = pair.matches(in: text.string, range: NSRange(location: 0, length: text.length))
        for match in matches.reversed() {
            let word = NSMutableAttributedString(attributedString: text.attributedSubstring(from: match.range(at: 1)))
            let reading = (text.string as NSString).substring(with: match.range(at: 2))
            word.addAttribute(attribute, value: annotation(reading), range: NSRange(location: 0, length: word.length))
            result.replaceCharacters(in: match.range, with: word)
        }
        for mark in [wordStart, readingStart, pairEnd] {
            result.mutableString.replaceOccurrences(
                of: mark,
                with: "",
                range: NSRange(location: 0, length: result.length)
            )
        }
        return result
    }

    /// Spaces out words that are narrower than their reading. Otherwise the label would cut off a reading at
    /// its edge. `NSLayoutManager`, which finds the link under a finger, knows the spacing but not the readings.
    static func spaceOutWords(in text: NSMutableAttributedString) {
        text.enumerateAttribute(attribute, in: NSRange(location: 0, length: text.length)) { value, range, _ in
            guard let value, let reading = reading(of: value),
                  let font = text.attribute(.font, at: range.location, effectiveRange: nil) as? UIFont
            else {
                return
            }
            let word = (text.string as NSString).substring(with: range)
            let missing = (reading as NSString).size(withAttributes: [.font: font.withSize(font.pointSize * sizeFactor)]).width
                - (word as NSString).size(withAttributes: [.font: font]).width
            if missing > 0 {
                text.addAttribute(.kern, value: (missing + 1) / CGFloat(word.count), range: range)
            }
        }
    }

    /// For a view that cannot draw readings above words, and for VoiceOver.
    static func bracketed(_ text: NSAttributedString) -> NSAttributedString {
        let result = NSMutableAttributedString(attributedString: text)
        let fullRange = NSRange(location: 0, length: text.length)
        text.enumerateAttribute(attribute, in: fullRange, options: .reverse) { value, range, _ in
            guard let value, let reading = reading(of: value) else { return }
            var attributes = text.attributes(at: NSMaxRange(range) - 1, effectiveRange: nil)
            attributes[attribute] = nil
            result.removeAttribute(attribute, range: range)
            result.insert(NSAttributedString(string: "(\(reading))", attributes: attributes), at: NSMaxRange(range))
        }
        return result
    }

    private static func annotation(_ reading: String) -> CTRubyAnnotation {
        CTRubyAnnotationCreateWithAttributes(
            .auto,
            .auto,
            .before,
            reading as CFString,
            [kCTRubyAnnotationSizeFactorAttributeName: sizeFactor] as CFDictionary
        )
    }

    private static func reading(of value: Any) -> String? {
        guard CFGetTypeID(value as CFTypeRef) == CTRubyAnnotationGetTypeID() else { return nil }
        return CTRubyAnnotationGetTextForPosition(value as! CTRubyAnnotation, .before) as String?
    }

    private static func rewrite(_ html: String, pair: (_ word: String, _ reading: String) -> String) -> String {
        guard html.contains("<rt") else { return html }

        enum Part { case word, reading, brackets }
        var output = ""
        var part: Part?
        var word = ""
        var reading = ""

        func finishPair() {
            let trimmed = reading.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                output += word
            } else if HTMLTokenizer.tokenize(word).contains(where: \.isText) {
                output += pair(word, trimmed)
            } else {
                output += word + trimmed
            }
            word = ""
            reading = ""
        }

        for token in HTMLTokenizer.tokenize(html) {
            switch token {
            case .openTag(_, "ruby"):
                finishPair()
                part = .word
            case .closeTag(_, "ruby"):
                finishPair()
                part = nil
            case .openTag(_, "rt") where part != nil:
                if !reading.isEmpty { finishPair() }
                part = .reading
            case .openTag(_, "rp") where part != nil:
                part = .brackets
            case .closeTag(_, "rt") where part != nil:
                finishPair()
                part = .word
            case .closeTag(_, "rp") where part != nil:
                part = .word
            default:
                switch part {
                case nil: output += token.raw
                case .word: word += token.raw
                case .reading: reading += token.isText ? token.raw : ""
                case .brackets: break
                }
            }
        }
        finishPair()
        return output
    }
}

private extension HTMLToken {
    var raw: String {
        switch self {
        case let .text(text): text
        case let .entity(raw, _), let .openTag(raw, _), let .closeTag(raw, _), let .voidTag(raw, _),
             let .unsafeContent(raw, _): raw
        }
    }

    var isText: Bool {
        switch self {
        case .text, .entity: true
        default: false
        }
    }
}
