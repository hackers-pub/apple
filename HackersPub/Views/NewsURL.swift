import Foundation

/// The parts of a shared link that News shows and opens.
enum NewsURL {
    static func host(from value: String) -> String {
        guard let host = URL(string: value)?.host(percentEncoded: false) else { return value }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

enum NewsExternalURLPolicy {
    static func allowedURL(from value: String) -> URL? {
        guard let url = URL(string: value),
              HTMLWebNavigationPolicy.isAllowedUserURL(url)
        else {
            return nil
        }
        return url
    }
}
