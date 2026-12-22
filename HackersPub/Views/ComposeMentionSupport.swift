import CoreGraphics
import Foundation

struct ComposeMentionMatch: Equatable {
    let query: String
    let range: NSRange

    static func == (lhs: ComposeMentionMatch, rhs: ComposeMentionMatch) -> Bool {
        lhs.query == rhs.query
            && lhs.range.location == rhs.range.location
            && lhs.range.length == rhs.range.length
    }
}

enum ComposeMentionSupport {
    private static let querySeparators = CharacterSet.whitespacesAndNewlines
        .union(CharacterSet(charactersIn: "<>()[]{}\"'`,!?;:"))

    static func activeMention(
        in content: String,
        selectedRange: NSRange
    ) -> ComposeMentionMatch? {
        let nsContent = content as NSString
        let cursor = max(0, min(selectedRange.location, nsContent.length))
        guard selectedRange.length == 0, cursor > 0 else { return nil }

        let beforeCursor = nsContent.substring(to: cursor) as NSString
        var searchLength = beforeCursor.length

        while searchLength > 0 {
            let atRange = beforeCursor.range(
                of: "@",
                options: .backwards,
                range: NSRange(location: 0, length: searchLength)
            )
            guard atRange.location != NSNotFound else { return nil }

            let startsAtBoundary: Bool
            if atRange.location > 0 {
                let previous = beforeCursor.character(at: atRange.location - 1)
                startsAtBoundary = isMentionBoundary(previous)
            } else {
                startsAtBoundary = true
            }

            guard startsAtBoundary else {
                searchLength = atRange.location
                continue
            }

            let queryLocation = atRange.location + 1
            let queryLength = cursor - queryLocation
            guard queryLength > 0 else { return nil }

            let query = beforeCursor.substring(
                with: NSRange(location: queryLocation, length: queryLength)
            )
            guard isValidQuery(query) else { return nil }

            return ComposeMentionMatch(
                query: query,
                range: NSRange(
                    location: atRange.location,
                    length: cursor - atRange.location
                )
            )
        }

        return nil
    }

    static func replacementRange(
        in content: String,
        mention: ComposeMentionMatch
    ) -> NSRange {
        let nsContent = content as NSString
        var end = min(mention.range.location + mention.range.length, nsContent.length)

        while end < nsContent.length {
            let character = nsContent.character(at: end)
            guard !CharacterSet.whitespaces.containsUnicodeScalar(character) else {
                end += 1
                while end < nsContent.length {
                    let nextCharacter = nsContent.character(at: end)
                    guard CharacterSet.whitespaces
                        .containsUnicodeScalar(nextCharacter)
                    else {
                        break
                    }
                    end += 1
                }
                break
            }

            let currentQuery = nsContent.substring(
                with: NSRange(
                    location: mention.range.location + 1,
                    length: end - mention.range.location - 1
                )
            )
            guard isContinuationCharacter(character, after: currentQuery) else { break }
            end += 1
        }

        return NSRange(
            location: mention.range.location,
            length: end - mention.range.location
        )
    }

    private static func isValidQuery(_ query: String) -> Bool {
        guard query.count <= 80,
              query.rangeOfCharacter(from: querySeparators) == nil
        else {
            return false
        }

        let handleParts = query.split(separator: "@", omittingEmptySubsequences: false)
        guard (1 ... 2).contains(handleParts.count),
              let username = handleParts.first,
              isValidUsernamePart(String(username))
        else {
            return false
        }

        if handleParts.count == 2 {
            return handleParts[1].isEmpty || isValidHostPrefix(String(handleParts[1]))
        }

        return true
    }

    private static func isMentionBoundary(_ utf16Value: unichar) -> Bool {
        guard let scalar = UnicodeScalar(Int(utf16Value)) else { return false }
        return CharacterSet.whitespacesAndNewlines.contains(scalar)
            || CharacterSet(charactersIn: "([{").contains(scalar)
    }

    private static func isValidUsernamePart(_ username: String) -> Bool {
        guard !username.isEmpty else { return false }

        let scalars = Array(username.unicodeScalars)
        for (index, scalar) in scalars.enumerated() {
            if isASCIILetterOrDigit(scalar) || scalar == "_" {
                continue
            }

            let isSeparator = scalar == "." || scalar == "-"
            let isInteriorSeparator = index > 0 && index < scalars.count - 1
            if isSeparator && isInteriorSeparator {
                continue
            }

            return false
        }

        return true
    }

    private static func isValidHostPrefix(_ host: String) -> Bool {
        guard host.count <= 253 else { return false }

        for scalar in host.unicodeScalars {
            guard isASCIILetterOrDigit(scalar) || scalar == "-" || scalar == "." else {
                return false
            }
        }

        return true
    }

    private static func isASCIILetterOrDigit(_ scalar: UnicodeScalar) -> Bool {
        (65 ... 90).contains(Int(scalar.value))
            || (97 ... 122).contains(Int(scalar.value))
            || (48 ... 57).contains(Int(scalar.value))
    }

    private static func isContinuationCharacter(
        _ utf16Value: unichar,
        after currentQuery: String
    ) -> Bool {
        guard let scalar = UnicodeScalar(Int(utf16Value)) else { return false }

        let parts = currentQuery.split(separator: "@", omittingEmptySubsequences: false)
        if parts.count == 1 {
            if isASCIILetterOrDigit(scalar) || scalar == "_" || scalar == "-" {
                return true
            }
            return scalar == "@" && !currentQuery.isEmpty
        }

        guard parts.count == 2 else { return false }
        return isASCIILetterOrDigit(scalar) || scalar == "-" || scalar == "."
    }
}

/// Puts the mention list next to the cursor without ever covering the line being typed.
enum ComposeMentionPanelPlacement {
    static let gap: CGFloat = 8
    static let maximumRowCount = 4
    static let minimumWidth: CGFloat = 220
    static let maximumWidth: CGFloat = 380

    /// `caretRect` and the result are both relative to the visible part of the editor.
    static func frame(
        caretRect: CGRect,
        editorSize: CGSize,
        rowCount: Int,
        rowHeight: CGFloat
    ) -> CGRect {
        // A line scrolled out of view counts as sitting at the edge it left through.
        let lineTop = min(max(0, caretRect.minY), editorSize.height)
        let lineBottom = min(max(0, caretRect.maxY), editorSize.height)
        let spaceBelow = editorSize.height - lineBottom - gap
        let spaceAbove = lineTop - gap

        // A phone in landscape with the keyboard up: beside the cursor is the only place left.
        if max(spaceBelow, spaceAbove) < rowHeight,
           let frame = frameBesideCaret(caretRect: caretRect, editorSize: editorSize) {
            return frame
        }

        let width = max(minimumWidth, min(editorSize.width, maximumWidth))
        let x = min(max(0, caretRect.minX - gap), max(0, editorSize.width - width))
        // While searching, one row holds the status.
        let wantedHeight = CGFloat(min(max(rowCount, 1), maximumRowCount)) * rowHeight
        let isBelow = wantedHeight <= spaceBelow || spaceBelow >= spaceAbove
        // One row stays readable even when the editor is shorter than that.
        let height = max(rowHeight, min(wantedHeight, isBelow ? spaceBelow : spaceAbove))
        let y = isBelow ? lineBottom + gap : lineTop - gap - height
        return CGRect(x: x, y: y, width: width, height: height)
    }

    private static func frameBesideCaret(caretRect: CGRect, editorSize: CGSize) -> CGRect? {
        let spaceAfter = editorSize.width - caretRect.maxX - gap
        if spaceAfter >= minimumWidth {
            let width = min(spaceAfter, maximumWidth)
            return CGRect(x: editorSize.width - width, y: 0, width: width, height: editorSize.height)
        }
        let spaceBefore = caretRect.minX - gap
        guard spaceBefore >= minimumWidth else { return nil }
        return CGRect(x: 0, y: 0, width: min(spaceBefore, maximumWidth), height: editorSize.height)
    }
}

private extension CharacterSet {
    func containsUnicodeScalar(_ utf16Value: unichar) -> Bool {
        guard let scalar = UnicodeScalar(Int(utf16Value)) else { return false }
        return contains(scalar)
    }
}
