import Foundation
import NaturalLanguage

/// Guesses the language of a note, or returns `nil` when the text says too little.
enum ComposeLanguageDetector {
    static let minimumLatinLength = 20
    static let minimumConfidence = 0.6

    /// Hangul, kana and Han characters carry more text each than Latin letters. This keeps Korean
    /// or Japanese prose full of English terms from counting as English.
    private static let eastAsianWeight = 3

    private static let ignoredPatterns = [
        // Fenced and inline code.
        "(?s)```.*?(?:```|\\z)",
        "(?s)~~~.*?(?:~~~|\\z)",
        "(`+)(?!`)[^\\n]*?(?<!`)\\1(?!`)",
        // Web addresses, in ASCII only: Korean particles can follow one without a space.
        "(?i)\\b(?:https?://|www\\.)[\\x21-\\x7E&&[^<>()\\[\\]]]+",
        // Relative Markdown link targets.
        "(?<=\\])\\([^)\\s]*\\)",
        // Mentions, with or without a host.
        "(?<![A-Za-z0-9_/@])@[A-Za-z0-9_]+(?:[.-]+[A-Za-z0-9_]+)*"
            + "(?:@[A-Za-z0-9-]+(?:\\.[A-Za-z0-9-]+)*(?::[0-9]+)?)?"
    ]

    static func detect(in text: String) -> String? {
        let prose = prose(in: text)
        let letters = LetterCounts(prose)
        let eastAsian = letters.hangul + letters.kana + letters.han
        let outweighsLatin = eastAsian * eastAsianWeight >= letters.latin

        // These two scripts name their language, however short the text is.
        if letters.hangul > 0, letters.hangul >= letters.kana + letters.han, outweighsLatin {
            return "ko"
        }
        if letters.kana > 0, letters.kana * 10 >= letters.han, outweighsLatin {
            return "ja"
        }

        let isMostlyLatin = !outweighsLatin && letters.other * eastAsianWeight < letters.latin
        guard letters.total > 0, !isMostlyLatin || prose.count >= minimumLatinLength else { return nil }
        return recognizedLanguage(of: prose)
    }

    private static func prose(in text: String) -> String {
        ignoredPatterns
            .reduce(text) { result, pattern in
                result.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
            }
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    private static func recognizedLanguage(of prose: String) -> String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(prose)

        // Simplified and Traditional Chinese share a base code and count together.
        var confidences: [String: Double] = [:]
        for (language, confidence) in recognizer.languageHypotheses(withMaximum: 5) {
            let code = language.rawValue.split(separator: "-").first.map(String.init) ?? language.rawValue
            confidences[code, default: 0] += confidence
        }
        guard let best = confidences.max(by: { $0.value < $1.value }),
              best.value >= minimumConfidence,
              ComposeLanguageCatalog.codes.contains(best.key)
        else {
            return nil
        }
        return best.key
    }

    private struct LetterCounts {
        private(set) var hangul = 0
        private(set) var kana = 0
        private(set) var han = 0
        private(set) var latin = 0
        private(set) var other = 0

        var total: Int {
            hangul + kana + han + latin + other
        }

        init(_ text: String) {
            for scalar in text.unicodeScalars where scalar.properties.isAlphabetic {
                switch scalar.value {
                case 0x1100 ... 0x11FF, 0x3130 ... 0x318F, 0xA960 ... 0xA97F, 0xAC00 ... 0xD7FF:
                    hangul += 1
                case 0x30FC:
                    // The long-vowel mark also decorates other scripts.
                    break
                case 0x3041 ... 0x30FF, 0x31F0 ... 0x31FF, 0xFF66 ... 0xFF9D:
                    kana += 1
                case 0x3400 ... 0x4DBF, 0x4E00 ... 0x9FFF, 0xF900 ... 0xFAFF, 0x20000 ... 0x3FFFF:
                    han += 1
                case 0 ... 0x24F, 0x1E00 ... 0x1EFF:
                    latin += 1
                default:
                    other += 1
                }
            }
        }
    }
}
