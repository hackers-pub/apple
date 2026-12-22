import Foundation

enum HTMLWebNavigationKind: Equatable {
    case linkActivated
    case formSubmitted
    case other
}

struct HTMLWebNavigationRequest: Equatable {
    let url: URL?
    let kind: HTMLWebNavigationKind
    let isMainFrame: Bool
}

/// Defines the only routes an embedded HTML document may take.
/// A `loadHTMLString` document begins at `about:blank`; after that, every
/// navigation stays in the native routing path or is cancelled.
enum HTMLWebNavigationPolicy {
    enum Decision: Equatable {
        case allowInitialDocument
        case route(URL)
        /// Stay in the document and scroll to the element with this ID.
        case scroll(toElementID: String)
        case cancel
    }

    static func decision(
        for request: HTMLWebNavigationRequest,
        allowsInitialDocumentLoad: Bool
    ) -> Decision {
        guard request.isMainFrame else { return .cancel }

        // swiftlint:disable opening_brace
        if allowsInitialDocumentLoad,
           request.kind == .other,
           request.url?.absoluteString == "about:blank"
        {
            return .allowInitialDocument
        }
        // swiftlint:enable opening_brace

        if request.kind == .linkActivated,
           let elementID = elementID(inDocumentLink: request.url)
        {
            return .scroll(toElementID: elementID)
        }

        guard request.kind == .linkActivated,
              let url = request.url,
              isAllowedUserURL(url)
        else {
            return .cancel
        }

        return .route(url)
    }

    private static func elementID(inDocumentLink url: URL?) -> String? {
        // Not `url.fragment`, which is nil for the about: URLs that WebKit creates.
        let prefix = "about:blank#"
        guard let address = url?.absoluteString, address.hasPrefix(prefix),
              let elementID = String(address.dropFirst(prefix.count)).removingPercentEncoding,
              HTMLAttributePolicy.isElementID(elementID)
        else {
            return nil
        }
        return elementID
    }

    static func isAllowedUserURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              url.host?.isEmpty == false
        else {
            return false
        }
        #if DEBUG
            if E2ELaunchConfiguration.refusesProduction(url) { return false }
        #endif
        return true
    }
}
