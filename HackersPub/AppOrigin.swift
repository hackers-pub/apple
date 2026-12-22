import Foundation

/// The one server the app talks to. Every URL and handle that names it goes through here.
struct AppOrigin: Equatable, Sendable {
    static let production = AppOrigin(baseURL: URL(string: "https://hackers.pub")!)

    #if DEBUG
        /// Production, unless this launch carries a valid `-HPOriginOverride`.
        static var current: AppOrigin {
            E2ELaunchConfiguration.current?.origin ?? production
        }
    #else
        static var current: AppOrigin {
            production
        }
    #endif

    /// Scheme, host and optional port, without a trailing slash.
    let baseURL: URL

    var graphQLURL: URL {
        webURL(path: "/graphql")
    }

    var host: String {
        baseURL.host?.lowercased() ?? ""
    }

    var port: Int? {
        baseURL.port
    }

    /// The part after the last `@` in a local handle: `hackers.pub` or `localhost:18620`.
    var handleHost: String {
        port.map { "\(host):\($0)" } ?? host
    }

    /// Whether `url` has this origin's scheme, host and port.
    func contains(_ url: URL) -> Bool {
        url.scheme?.lowercased() == baseURL.scheme
            && url.host?.lowercased() == host
            && Self.effectivePort(of: url) == Self.effectivePort(of: baseURL)
    }

    /// `path` is unencoded. A missing leading slash is added.
    func webURL(path: String) -> URL {
        let absolutePath = path.hasPrefix("/") ? path : "/\(path)"
        var components = URLComponents()
        components.scheme = baseURL.scheme
        components.host = host
        components.port = port
        components.percentEncodedPath = absolutePath
            .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "/"
        return components.url ?? baseURL
    }

    private static func effectivePort(of url: URL) -> Int? {
        if let port = url.port { return port }
        switch url.scheme?.lowercased() {
        case "https": return 443
        case "http": return 80
        default: return nil
        }
    }
}
