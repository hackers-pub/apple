import Apollo
import Foundation
import os

/// The feature an error came from. Used for logging, never shown.
enum ErrorContext: String, Sendable {
    case timeline, explore, bookmarks, notifications, search, news, newsAdmin
    case profile, editProfile, postDetail, postAction, engagementList, relationship
    case compose, upload, articleEditor, articleRead, translation
    case signIn, passkey, settings, imageAction, accountDeletion
}

/// An error that is safe to show. It carries no server text.
struct UserFacingError: LocalizedError, Equatable, Sendable {
    enum Category: Equatable, Sendable {
        case offline
        case timedOut
        case serverBusy(retryAfter: TimeInterval?)
        case signedOut
        case notAllowed
        case notFound
        case invalidInput(field: String?)
        case conflict
        case tooLarge
        case unsupported
        case unknown
    }

    let category: Category
    let context: ErrorContext

    var errorDescription: String? {
        switch category {
        case .offline:
            NSLocalizedString("userError.offline", comment: "No network connection")
        case .timedOut:
            NSLocalizedString("userError.timedOut", comment: "Request timed out")
        case let .serverBusy(retryAfter):
            Self.serverBusyDescription(retryAfter: retryAfter)
        case .signedOut:
            NSLocalizedString("userError.signedOut", comment: "Sign-in required")
        case .notAllowed:
            NSLocalizedString("userError.notAllowed", comment: "Permission denied")
        case .notFound:
            NSLocalizedString("userError.notFound", comment: "Content missing")
        case .invalidInput:
            NSLocalizedString("userError.invalidInput", comment: "Input rejected")
        case .conflict:
            NSLocalizedString("userError.conflict", comment: "Changed elsewhere")
        case .tooLarge:
            NSLocalizedString("userError.tooLarge", comment: "Content too large")
        case .unsupported:
            NSLocalizedString("userError.unsupported", comment: "Unsupported content")
        case .unknown:
            NSLocalizedString("userError.unknown", comment: "Unclassified failure")
        }
    }

    /// Whether repeating the same request could succeed. It does not mean that
    /// repeating is safe: a note may already have been posted.
    var isRetryable: Bool {
        switch category {
        case .offline, .timedOut, .serverBusy, .unknown:
            true
        case .signedOut, .notAllowed, .notFound, .invalidInput, .conflict, .tooLarge, .unsupported:
            false
        }
    }

    private static func serverBusyDescription(retryAfter: TimeInterval?) -> String {
        guard let retryAfter, retryAfter >= 1 else {
            return NSLocalizedString("userError.serverBusy", comment: "Server overloaded")
        }
        let wait = Duration.seconds(retryAfter.rounded(.up))
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
        return String(
            format: NSLocalizedString("userError.serverBusyRetryAfter", comment: "Server overloaded; wait time"),
            wait
        )
    }
}

/// Lets a feature's own error type choose its category.
protocol UserFacingErrorConvertible: Error {
    var userFacingCategory: UserFacingError.Category { get }
}

/// What a service adapter throws when a response arrived but the operation did
/// not succeed. Transport errors are thrown unchanged.
enum ServiceResponseError: UserFacingErrorConvertible {
    case notAuthenticated
    case notAllowed
    case notFound
    case invalidInput(field: String?)
    case conflict
    case graphQL([GraphQLError])
    case unexpectedResponse

    var userFacingCategory: UserFacingError.Category {
        switch self {
        case .notAuthenticated: .signedOut
        case .notAllowed: .notAllowed
        case .notFound: .notFound
        case let .invalidInput(field): .invalidInput(field: field)
        case .conflict: .conflict
        case let .graphQL(errors): UserFacingErrorMapper.category(forGraphQLErrors: errors)
        case .unexpectedResponse: .unknown
        }
    }
}

enum UserFacingErrorMapper {
    private static let logger = Logger(subsystem: "pub.hackers.HackersPub", category: "UserFacingError")
    private static let maximumRetryAfter: TimeInterval = 24 * 60 * 60
    private static let maximumWrapperDepth = 5

    /// Callers drop cancellations before mapping; see `isCancellation`.
    static func map(_ error: any Error, context: ErrorContext) -> UserFacingError {
        if let error = error as? UserFacingError {
            return error
        }
        log(error, context: context)
        return UserFacingError(category: category(for: error, depth: 0), context: context)
    }

    static func map(graphQLErrors: [GraphQLError], context: ErrorContext) -> UserFacingError {
        for error in graphQLErrors {
            log(error, context: context)
        }
        return UserFacingError(category: category(forGraphQLErrors: graphQLErrors), context: context)
    }

    static func isCancellation(_ error: any Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    static func category(
        forHTTPStatus status: Int,
        retryAfter: String? = nil,
        now: Date = .now
    ) -> UserFacingError.Category {
        switch status {
        case 401: .signedOut
        case 403: .notAllowed
        case 404, 410: .notFound
        case 408: .timedOut
        case 409, 412: .conflict
        case 413: .tooLarge
        case 415: .unsupported
        case 400, 422: .invalidInput(field: nil)
        case 425, 429, 500 ... 599:
            .serverBusy(retryAfter: retryAfter.flatMap { retryInterval(from: $0, now: now) })
        default: .unknown
        }
    }

    static func category(forGraphQLErrors errors: [GraphQLError]) -> UserFacingError.Category {
        errors.lazy.map(category(forGraphQLError:)).first { $0 != .unknown } ?? .unknown
    }

    private static func log(_ error: any Error, context: ErrorContext) {
        logger.error(
            "\(context.rawValue, privacy: .public): \(String(reflecting: error), privacy: .private)"
        )
    }

    private static func category(for error: any Error, depth: Int) -> UserFacingError.Category {
        guard depth < maximumWrapperDepth else { return .unknown }

        switch error {
        case let error as UserFacingError:
            return error.category
        case let error as any UserFacingErrorConvertible:
            return error.userFacingCategory
        case let error as ResponseCodeInterceptor.ResponseCodeError:
            return category(
                forHTTPStatus: error.response.statusCode,
                retryAfter: error.response.value(forHTTPHeaderField: "Retry-After")
            )
        case let error as GraphQLError:
            return category(forGraphQLError: error)
        case let error as GraphQLExecutionError:
            return category(for: error.underlying, depth: depth + 1)
        case let error as URLError:
            return category(for: error)
        default:
            guard let underlying = (error as NSError).userInfo[NSUnderlyingErrorKey] as? any Error else {
                return .unknown
            }
            return category(for: underlying, depth: depth + 1)
        }
    }

    private static func category(for error: URLError) -> UserFacingError.Category {
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff,
             .callIsActive, .cannotFindHost, .dnsLookupFailed:
            .offline
        case .timedOut:
            .timedOut
        case .cannotConnectToHost:
            .serverBusy(retryAfter: nil)
        case .userAuthenticationRequired:
            .signedOut
        case .noPermissionsToReadFile:
            .notAllowed
        case .fileDoesNotExist, .resourceUnavailable:
            .notFound
        case .dataLengthExceedsMaximum:
            .tooLarge
        case .badURL, .unsupportedURL:
            .unsupported
        default:
            .unknown
        }
    }

    private static func category(forGraphQLError error: GraphQLError) -> UserFacingError.Category {
        let extensions = error.extensions
        if let code = extensions?["code"] as? String,
           let category = category(forGraphQLCode: code) {
            return category
        }
        if let http = extensions?["http"] as? [String: Any], let status = http["status"] as? Int {
            return category(forHTTPStatus: status)
        }
        // The server's authorization plugin reports no code, only this prefix.
        if error.message?.hasPrefix("Not authorized") == true {
            return .notAllowed
        }
        return .unknown
    }

    private static func category(forGraphQLCode code: String) -> UserFacingError.Category? {
        switch code.uppercased() {
        case "AUTHENTICATION_REQUIRED", "UNAUTHENTICATED", "UNAUTHORIZED": .signedOut
        case "FORBIDDEN": .notAllowed
        case "NOT_FOUND": .notFound
        case "BAD_USER_INPUT": .invalidInput(field: nil)
        case "CONFLICT": .conflict
        case "PAYLOAD_TOO_LARGE": .tooLarge
        case "RATE_LIMITED", "TOO_MANY_REQUESTS", "SERVICE_UNAVAILABLE": .serverBusy(retryAfter: nil)
        default: nil
        }
    }

    /// Parses both forms of `Retry-After`: a number of seconds or an HTTP date.
    private static func retryInterval(from header: String, now: Date) -> TimeInterval? {
        let value = header.trimmingCharacters(in: .whitespaces)
        let interval: TimeInterval
        if let seconds = Int(value) {
            interval = TimeInterval(seconds)
        } else {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(identifier: "GMT")
            formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
            guard let date = formatter.date(from: value) else { return nil }
            interval = date.timeIntervalSince(now)
        }
        return interval > 0 ? min(interval, maximumRetryAfter) : nil
    }
}
