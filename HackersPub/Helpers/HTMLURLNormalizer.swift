import Foundation

/// Canonicalizes a URL supplied by WebKit without re-encoding its fragment.
/// Existing percent escapes are preserved exactly; malformed escapes are
/// rejected rather than silently turned into a different destination.
enum HTMLURLNormalizer {
    static func normalize(_ rawURL: String) -> URL? {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              containsOnlyValidPercentEscapes(trimmed),
              let encoded = encodingPathQueryAndFragment(in: trimmed),
              let url = URLComponents(string: encoded)?.url,
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host()?.isEmpty == false
        else {
            return nil
        }
        return url
    }

    private static func encodingPathQueryAndFragment(in value: String) -> String? {
        let scalars = value.unicodeScalars
        guard value.utf8.contains(HTMLASCII.percent),
              let schemeDelimiter = value.range(of: "://", options: .literal),
              let start = scalars[schemeDelimiter.upperBound...].firstIndex(where: {
                  $0 == "/" || $0 == "?" || $0 == "#"
              })
        else {
            return value
        }

        // Foundation may re-encode existing escapes when the same component also
        // needs escaping. Encode the resource first, leaving the authority to Foundation for IDNA.
        var allowed = CharacterSet.urlQueryAllowed
        allowed.insert(charactersIn: "%")
        var result = String(scalars[..<start])
        let parts = scalars[start...].split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
        for (offset, part) in parts.enumerated() {
            guard let encoded = String(part).addingPercentEncoding(withAllowedCharacters: allowed) else {
                return nil
            }
            if offset > 0 { result.append("#") }
            result.append(encoded)
        }
        return result
    }

    private static func containsOnlyValidPercentEscapes(_ value: String) -> Bool {
        let utf8 = value.utf8
        var index = utf8.startIndex
        while index < utf8.endIndex {
            guard utf8[index] == HTMLASCII.percent else {
                index = utf8.index(after: index)
                continue
            }

            let first = utf8.index(after: index)
            guard first < utf8.endIndex else { return false }
            let second = utf8.index(after: first)
            guard second < utf8.endIndex,
                  utf8[first].isASCIIHexDigit,
                  utf8[second].isASCIIHexDigit
            else {
                return false
            }
            index = utf8.index(after: second)
        }
        return true
    }
}
