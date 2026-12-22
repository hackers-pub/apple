import Foundation
import SentrySwift

/// Removes private data from crash and performance reports. Structure stays, such as status codes and
/// class names; addresses of pages, tokens, identifiers and anything a person wrote do not.
enum SentryScrubber {
    /// Everything else goes, such as the titles of screens and buttons, which can be a name or an article.
    private static let allowedBreadcrumbKeys: Set<String> = [
        "url", "method", "status_code", "reason", "request_body_size", "response_body_size", "request_start",
        "state", "action", "connectivity", "level", "plugged", "position",
        "screen", "beingPresented", "presentingViewController", "parentViewController",
        "window", "window_isKeyWindow", "window_windowLevel", "is_window_rootViewController", "view"
    ]

    private static let removedSpanKeys = ["http.query", "http.fragment", "file.path"]

    /// In this order: a quoted string can contain any of the others.
    private static let textReplacements = [
        (#""(?:\\.|[^"\\])*(?:"|$)"#, "\"…\""),
        (#"(?i)\bbearer\s+\S+"#, "Bearer [removed]"),
        (#"@?[\w.%+-]+@[\w-]+(?:\.[\w-]+)+"#, "[address]"),
        (#"(?i)\b[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\b"#, "[id]"),
        (#"(?i)\b(token|session(?:id)?|password)=[^\s&]+"#, "$1=[removed]"),
        // Lower case only, because the description of an NSError contains "Code=".
        (#"\bcode=[^\s&]+"#, "code=[removed]"),
        // Server IDs and other opaque values. Mangled Swift names look similar.
        (#"(?<![\w$/+])(?!_Tt|\$s)(?=\S*[0-9])(?=\S*[a-z])(?=\S*[A-Z])[\w/+-]{32,}={0,2}"#, "[id]")
    ]

    static func scrub(breadcrumb: Breadcrumb) -> Breadcrumb {
        breadcrumb.message = breadcrumb.message.map { scrub(text: $0) }
        for (key, value) in breadcrumb.data ?? [:] {
            if !allowedBreadcrumbKeys.contains(key) {
                breadcrumb.setData(value: nil, key: key)
            } else if key == "url" {
                breadcrumb.setData(value: (value as? String).map { scrub(url: $0) }, key: key)
            }
        }
        return breadcrumb
    }

    static func scrub(event: Event) -> Event {
        event.user = event.user?.userId.map { User(userId: $0) }
        event.message = event.message.map { SentryMessage(formatted: scrub(text: $0.formatted)) }
        event.extra = nil
        event.breadcrumbs = event.breadcrumbs?.map(scrub(breadcrumb:))
        for exception in event.exceptions ?? [] {
            exception.value = exception.value.map { scrub(text: $0) }
            exception.mechanism?.desc = exception.mechanism?.desc.map { scrub(text: $0) }
        }
        if let request = event.request {
            let scrubbed = SentryRequest()
            scrubbed.url = request.url.map { scrub(url: $0) }
            scrubbed.method = request.method
            scrubbed.bodySize = request.bodySize
            event.request = scrubbed
        }
        if let response = event.context?["response"] {
            event.context?["response"] = response.filter { ["status_code", "body_size"].contains($0.key) }
        }
        return event
    }

    static func scrub(span: any Span) -> any Span {
        span.spanDescription = span.spanDescription.map { scrub(text: $0) }
        if let url = span.data["url"] as? String {
            span.setData(value: scrub(url: url), key: "url")
        }
        for key in removedSpanKeys {
            span.removeData(key: key)
        }
        return span
    }

    /// Keeps only what tells the app's own requests from others. Paths and hosts say what someone read.
    static func scrub(url string: String, origin: AppOrigin = .current) -> String {
        guard let url = URL(string: string), let scheme = url.scheme?.lowercased() else { return "[url]" }
        guard scheme == "https" || scheme == "http" else { return "\(scheme):[removed]" }
        guard origin.contains(url) else { return "\(scheme)://[other]" }
        let path = switch url.path {
        case "", "/": ""
        case origin.graphQLURL.path: url.path
        default: "/[removed]"
        }
        return origin.baseURL.absoluteString + path
    }

    static func scrub(text: String) -> String {
        let withoutURLs = text.replacing(/[A-Za-z][A-Za-z0-9+.\-]*:\/\/[^\s"'<>]+/) { match in
            scrub(url: String(match.output))
        }
        return textReplacements.reduce(withoutURLs) { text, replacement in
            text.replacingOccurrences(of: replacement.0, with: replacement.1, options: .regularExpression)
        }
    }
}
