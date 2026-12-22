import Apollo
import Foundation

/// Tells a request the server certainly did not carry out from one it may have.
enum RequestDelivery {
    /// Whether the server may have carried out a request that ended in `error`. Repeating such a
    /// request can create a duplicate, because the server does not recognize repeats.
    static func mayHaveSucceeded(after error: any Error) -> Bool {
        switch error {
        case let error as URLError:
            !neverSentCodes.contains(error.code)
        case let error as ResponseCodeInterceptor.ResponseCodeError:
            // A refusal is final. A timeout or gateway error says nothing about the server behind it.
            error.response.statusCode == 408 || error.response.statusCode >= 500
        case let error as any UserFacingErrorConvertible:
            error.userFacingCategory == .unknown
        default:
            true
        }
    }

    private static let neverSentCodes: Set<URLError.Code> = [
        .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff, .callIsActive,
        .cannotFindHost, .dnsLookupFailed, .cannotConnectToHost, .badURL, .unsupportedURL,
        .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
        .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid,
        .appTransportSecurityRequiresSecureConnection, .userAuthenticationRequired
    ]
}
