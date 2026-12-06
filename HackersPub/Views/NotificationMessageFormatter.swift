import Foundation

enum NotificationMessageKind: CaseIterable, Hashable, Sendable {
    case followed
    case mentioned
    case replied
    case quoted
    case reacted
    case shared
    case pollEnded
    case sharedPostUpdated
    case quotedPostUpdated
    case organizationInvitation
    case organizationConversionRequest

    var localizationComponent: String {
        switch self {
        case .followed:
            "followed"
        case .mentioned:
            "mentioned"
        case .replied:
            "replied"
        case .quoted:
            "quoted"
        case .reacted:
            "reacted"
        case .shared:
            "shared"
        case .pollEnded:
            "pollEnded"
        case .sharedPostUpdated:
            "sharedPostUpdated"
        case .quotedPostUpdated:
            "quotedPostUpdated"
        case .organizationInvitation:
            "organizationInvitation"
        case .organizationConversionRequest:
            "organizationConversionRequest"
        }
    }
}

enum NotificationMessageActorCount: CaseIterable, Sendable {
    case one
    case two
    case many
    case manyPlus

    var localizationComponent: String {
        switch self {
        case .one:
            "one"
        case .two:
            "two"
        case .many:
            "many"
        case .manyPlus:
            "manyPlus"
        }
    }
}

struct NotificationActorDisplayName: Equatable, Sendable {
    let nameHTML: String?
    let handle: String
}

struct NotificationFormattedMessage: Equatable, Sendable {
    let html: String
    let accessibilityText: String
}

enum NotificationMessageFormatter {
    private static let discardContentsTags: Set<String> = [
        "form", "frameset", "iframe", "math", "object", "script", "style", "svg", "template"
    ]

    private struct TagStartPrefix {
        let isClosing: Bool
        let nameStart: String.Index
    }

    private struct SanitizedDisplayName {
        let html: String
        let accessibilityText: String?
        let hasVisibleContent: Bool
    }

    static func format(
        actors: [NotificationActorDisplayName],
        kind: NotificationMessageKind,
        hasMoreActors: Bool = false,
        localized: ((String) -> String)? = nil
    ) -> NotificationFormattedMessage {
        let localize = localized ?? { key in
            NSLocalizedString(key, comment: "Notification message format")
        }
        let unknownActor = localize("notifications.actor.unknown")
        let resolvedActors = actors.compactMap { resolveDisplayName(for: $0, unknownActor: unknownActor) }
        let htmlNames = resolvedActors.isEmpty ? [escapeHTML(unknownActor)] : resolvedActors.map(\.html)
        let plainNames = resolvedActors.isEmpty ? [unknownActor] : resolvedActors.map(\.accessibilityText)
        let actorCount = actorCount(for: resolvedActors.count, hasMoreActors: hasMoreActors)
        let key = "notifications.message.\(kind.localizationComponent).\(actorCount.localizationComponent)"
        let template = localize(key)

        return NotificationFormattedMessage(
            html: render(template: template, names: htmlNames, actorCount: actorCount),
            accessibilityText: render(template: template, names: plainNames, actorCount: actorCount)
        )
    }

    static func format(
        actorNames: [String],
        kind: NotificationMessageKind,
        hasMoreActors: Bool = false,
        localized: ((String) -> String)? = nil
    ) -> NotificationFormattedMessage {
        let actors = actorNames
            .filter { !$0.isEmpty }
            .map { NotificationActorDisplayName(nameHTML: nil, handle: $0) }
        return format(
            actors: actors,
            kind: kind,
            hasMoreActors: hasMoreActors,
            localized: localized
        )
    }

    private static func resolveDisplayName(
        for actor: NotificationActorDisplayName,
        unknownActor: String
    ) -> (html: String, accessibilityText: String)? {
        let trimmedHandle = actor.handle.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackHandle = trimmedHandle.isEmpty ? nil : trimmedHandle

        if let nameHTML = actor.nameHTML,
           !nameHTML.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        {
            let sanitized = sanitizeDisplayNameHTML(nameHTML)
            if sanitized.hasVisibleContent {
                return (
                    html: sanitized.html,
                    accessibilityText: sanitized.accessibilityText ?? fallbackHandle ?? unknownActor
                )
            }
        }

        if let fallbackHandle {
            return (
                html: escapeHTML(fallbackHandle),
                accessibilityText: fallbackHandle
            )
        }

        return nil
    }

    private static func sanitizeDisplayNameHTML(_ html: String) -> SanitizedDisplayName {
        let utf8 = html.utf8
        var htmlBytes: [UInt8] = []
        htmlBytes.reserveCapacity(utf8.count)
        var plainTextBytes: [UInt8] = []
        plainTextBytes.reserveCapacity(utf8.count)
        var index = utf8.startIndex
        var tagEndScanner = HTMLUTF8TagEndScanner(utf8: utf8)
        var hasKeptImage = false

        while index < utf8.endIndex {
            if utf8[index] != HTMLASCII.lessThan {
                let textStart = index
                repeat {
                    index = utf8.index(after: index)
                } while index < utf8.endIndex && utf8[index] != HTMLASCII.lessThan
                appendSanitizedHTMLText(in: utf8, from: textStart, to: index, to: &htmlBytes)
                let rawText = String(decoding: utf8[textStart ..< index], as: UTF8.self)
                plainTextBytes.append(contentsOf: decodePreviewHTMLEntities(rawText).utf8)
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
                  let tagEnd = tagEndScanner.tagEnd(from: afterLT)
            else {
                htmlBytes.append(contentsOf: "&lt;".utf8)
                plainTextBytes.append(HTMLASCII.lessThan)
                index = afterLT
                continue
            }

            var nameEnd = prefix.nameStart
            while nameEnd < tagEnd, utf8[nameEnd].isHTMLTagNameByte {
                nameEnd = utf8.index(after: nameEnd)
            }
            guard nameEnd > prefix.nameStart else {
                htmlBytes.append(contentsOf: "&lt;".utf8)
                plainTextBytes.append(HTMLASCII.lessThan)
                index = afterLT
                continue
            }

            let tagName = HTMLUTF8Scanner.lowercasedASCIIString(in: utf8, from: prefix.nameStart, to: nameEnd)
            let afterTag = utf8.index(after: tagEnd)

            if discardContentsTags.contains(tagName) {
                if !prefix.isClosing {
                    index = HTMLRawTextScanner.indexAfterClosingTag(named: tagName, in: html, from: afterTag)
                        ?? utf8.endIndex
                } else {
                    index = afterTag
                }
                continue
            }

            if !prefix.isClosing, tagName == "img" {
                let attributes = parseImageAttributes(in: utf8, from: nameEnd, to: tagEnd)
                if let renderedImage = renderSanitizedImage(attributes: attributes) {
                    htmlBytes.append(contentsOf: renderedImage.html.utf8)
                    hasKeptImage = true
                    if let altText = renderedImage.altText {
                        appendSpaceSeparator(to: &plainTextBytes)
                        plainTextBytes.append(contentsOf: altText.utf8)
                        appendSpaceSeparator(to: &plainTextBytes)
                    }
                }
                index = afterTag
                continue
            }

            if !prefix.isClosing, tagName == "br" {
                appendSpaceSeparator(to: &htmlBytes)
                appendSpaceSeparator(to: &plainTextBytes)
            }

            index = afterTag
        }

        let trimmedHTML = String(decoding: htmlBytes, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let plainText = String(decoding: plainTextBytes, as: UTF8.self)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        let nonEmptyPlainText = plainText.isEmpty ? nil : plainText
        let hasVisibleContent = hasKeptImage || nonEmptyPlainText != nil

        return SanitizedDisplayName(
            html: trimmedHTML,
            accessibilityText: nonEmptyPlainText,
            hasVisibleContent: hasVisibleContent
        )
    }

    private static func appendSanitizedHTMLText(
        in utf8: String.UTF8View,
        from start: String.Index,
        to end: String.Index,
        to output: inout [UInt8]
    ) {
        var index = start
        while index < end {
            let byte = utf8[index]
            switch byte {
            case HTMLASCII.greaterThan:
                output.append(contentsOf: "&gt;".utf8)
                index = utf8.index(after: index)
            case HTMLASCII.ampersand:
                if let entityEnd = validHTMLEntityEnd(in: utf8, from: index, limit: end) {
                    output.append(contentsOf: utf8[index ..< entityEnd])
                    index = entityEnd
                } else {
                    output.append(contentsOf: "&amp;".utf8)
                    index = utf8.index(after: index)
                }
            default:
                output.append(byte)
                index = utf8.index(after: index)
            }
        }
    }

    private static func validHTMLEntityEnd(
        in utf8: String.UTF8View,
        from start: String.Index,
        limit: String.Index
    ) -> String.Index? {
        var probe = utf8.index(after: start)
        guard probe < limit else { return nil }

        if utf8[probe] == HTMLASCII.hash {
            probe = utf8.index(after: probe)
            guard probe < limit else { return nil }

            let isHex: Bool
            if utf8[probe].lowercasedASCII == 0x78 {
                isHex = true
                probe = utf8.index(after: probe)
            } else {
                isHex = false
            }

            var codePoint: UInt32 = 0
            var digitCount = 0
            while probe < limit, utf8[probe] != HTMLASCII.semicolon {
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
                  probe < limit,
                  utf8[probe] == HTMLASCII.semicolon,
                  codePoint > 0,
                  Unicode.Scalar(codePoint) != nil
            else {
                return nil
            }
            return utf8.index(after: probe)
        }

        guard utf8[probe].isASCIILetter else { return nil }
        var nameLength = 0
        while probe < limit, utf8[probe] != HTMLASCII.semicolon {
            let byte = utf8[probe]
            guard byte.isASCIILetter || byte.isASCIIDigit else { return nil }
            nameLength += 1
            if nameLength > 32 {
                return nil
            }
            probe = utf8.index(after: probe)
        }

        guard nameLength >= 2,
              probe < limit,
              utf8[probe] == HTMLASCII.semicolon
        else {
            return nil
        }
        return utf8.index(after: probe)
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
        while probe < utf8.endIndex, utf8[probe].isHTMLWhitespace {
            probe = utf8.index(after: probe)
        }
        guard probe < utf8.endIndex, utf8[probe].isASCIILetter else { return nil }
        return TagStartPrefix(isClosing: true, nameStart: probe)
    }

    private static func parseImageAttributes(
        in utf8: String.UTF8View,
        from start: String.Index,
        to end: String.Index
    ) -> [String: String] {
        var attributes: [String: String] = [:]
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
                value = readAttributeValue(in: utf8, index: &index, end: end)
            }

            if let value, attributes[name] == nil {
                attributes[name] = value
            }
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
            if utf8[index] == HTMLASCII.slash, utf8.index(after: index) == end {
                break
            }
            index = utf8.index(after: index)
        }
        return String(decoding: utf8[valueStart ..< index], as: UTF8.self)
    }

    private static func renderSanitizedImage(
        attributes: [String: String]
    ) -> (html: String, altText: String?)? {
        guard let rawSrc = attributes["src"] else { return nil }
        let decodedSrc = decodePreviewHTMLEntities(rawSrc)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard isAllowedHTTPURL(decodedSrc) else { return nil }

        var parts = ["src=\"\(escapeAttribute(decodedSrc))\""]
        var nonEmptyAlt: String?

        if let rawAlt = attributes["alt"] {
            let decodedAlt = decodePreviewHTMLEntities(rawAlt)
            if !decodedAlt.isEmpty {
                parts.append("alt=\"\(escapeAttribute(decodedAlt))\"")
            }
            let trimmedAlt = decodedAlt.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedAlt.isEmpty {
                nonEmptyAlt = trimmedAlt
            }
        }

        if let rawWidth = attributes["width"] {
            let decodedWidth = decodePreviewHTMLEntities(rawWidth)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let numericWidth = Int(decodedWidth), numericWidth > 0 {
                parts.append("width=\"\(numericWidth)\"")
            }
        }

        if let rawHeight = attributes["height"] {
            let decodedHeight = decodePreviewHTMLEntities(rawHeight)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let numericHeight = Int(decodedHeight), numericHeight > 0 {
                parts.append("height=\"\(numericHeight)\"")
            }
        }

        return (html: "<img \(parts.joined(separator: " "))>", altText: nonEmptyAlt)
    }

    private static func isAllowedHTTPURL(_ value: String) -> Bool {
        guard !value.isEmpty,
              !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              let components = URLComponents(string: value),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              components.host?.isEmpty == false
        else {
            return false
        }
        return true
    }

    private static func escapeAttribute(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    private static func appendSpaceSeparator(to outputBytes: inout [UInt8]) {
        guard outputBytes.last?.isHTMLWhitespace != true else { return }
        outputBytes.append(HTMLASCII.space)
    }

    private static func render(
        template: String,
        names: [String],
        actorCount: NotificationMessageActorCount
    ) -> String {
        switch actorCount {
        case .one:
            String(format: template, locale: .current, arguments: [names[0]])
        case .two:
            String(format: template, locale: .current, arguments: [names[0], names[1]])
        case .many, .manyPlus:
            String(format: template, locale: .current, arguments: [names[0], names.count - 1])
        }
    }

    private static func escapeHTML(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    private static func actorCount(
        for count: Int,
        hasMoreActors: Bool
    ) -> NotificationMessageActorCount {
        switch count {
        case 0, 1:
            .one
        case 2:
            .two
        default:
            hasMoreActors ? .manyPlus : .many
        }
    }
}
