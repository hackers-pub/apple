@preconcurrency import Apollo
import Foundation

/// Client-side mirror of the server's `reportContent` reason rule: the
/// server trims the reason and requires 10–4096 JavaScript string units
/// (UTF-16 code units), so the count here uses `utf16` rather than
/// grapheme clusters.
enum ReportReasonPolicy {
    static let minimumLength = 10
    static let maximumLength = 4096

    enum Validity: Equatable {
        case tooShort
        case valid
        case tooLong
    }

    static func normalized(_ reason: String) -> String {
        reason.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func length(of reason: String) -> Int {
        normalized(reason).utf16.count
    }

    static func validity(of reason: String) -> Validity {
        let length = length(of: reason)
        if length < minimumLength {
            return .tooShort
        }
        if length > maximumLength {
            return .tooLong
        }
        return .valid
    }
}

/// What the viewer is reporting: a post (`Note`, `Article`, or `Question`)
/// or an actor.  `id` is the GraphQL global ID passed as `targetId`.
struct ReportContentTarget: Identifiable, Equatable {
    enum Kind: Equatable {
        case post
        case actor
    }

    let id: String
    let kind: Kind
    /// The reported actor's fediverse handle (the post author for posts).
    let handle: String
}

enum ReportContentOutcome: Equatable {
    case submitted
    /// The viewer already has an open report on this target.
    case alreadyReported
    case invalidReason
    /// The target no longer exists, is not visible, or is the viewer.
    case targetUnavailable
    case notAuthenticated
    case failed
}

/// The `ReportContentResult` member the server returned, reduced to what
/// the outcome mapping needs.
enum ReportContentResponse: Equatable {
    case flag
    case duplicateReport
    case invalidInput(path: String)
    case notAuthenticated
    case unknown
}

enum ReportContentOutcomeMapper {
    static func outcome(
        for response: ReportContentResponse?,
        hasGraphQLErrors: Bool
    ) -> ReportContentOutcome {
        switch response {
        case .flag:
            return .submitted
        case .duplicateReport:
            return .alreadyReported
        case let .invalidInput(path):
            return path == "reason" ? .invalidReason : .targetUnavailable
        case .notAuthenticated:
            return .notAuthenticated
        case .unknown, .none:
            // A wrong-typed or malformed ID is reported as a top-level
            // GraphQL error with `data: null`, not as a union member.
            return hasGraphQLErrors ? .targetUnavailable : .failed
        }
    }
}

/// Facts about the target that only the server knows reliably: whether it
/// lives on a remote instance (forwarding is meaningful only then) and
/// whether it belongs to the viewer (self-reports are rejected).
struct ReportTargetDetails: Equatable {
    let isRemote: Bool
    let isViewer: Bool
}

typealias ReportContentPerformer = @MainActor (
    HackersPub.ReportContentMutation
) async throws -> ReportContentOutcome

typealias ReportTargetDetailsLoader = @MainActor (String) async -> ReportTargetDetails?

final class ContentReportDispatcher: Sendable {
    static let live = ContentReportDispatcher(
        perform: { mutation in
            let response = try await apolloClient.perform(mutation: mutation)
            let result = response.data?.reportContent
            let reduced: ReportContentResponse? = result.map { result in
                if result.asFlag != nil {
                    return .flag
                }
                if result.asDuplicateReportError != nil {
                    return .duplicateReport
                }
                if let invalidInput = result.asInvalidInputError {
                    return .invalidInput(path: invalidInput.inputPath)
                }
                if result.asNotAuthenticatedError != nil {
                    return .notAuthenticated
                }
                return .unknown
            }
            return ReportContentOutcomeMapper.outcome(
                for: reduced,
                hasGraphQLErrors: response.errors?.isEmpty == false
            )
        },
        loadDetails: { targetID in
            guard let response = try? await apolloClient.fetch(
                query: HackersPub.ReportTargetQuery(id: targetID),
                cachePolicy: .networkOnly
            ), let node = response.data?.node else {
                return nil
            }
            if let actor = node.asActor {
                return ReportTargetDetails(isRemote: !actor.local, isViewer: actor.isViewer)
            }
            if let post = node.asPost {
                return ReportTargetDetails(
                    isRemote: !post.actor.local,
                    isViewer: post.actor.isViewer
                )
            }
            return nil
        }
    )

    private let perform: ReportContentPerformer
    private let loadDetailsHandler: ReportTargetDetailsLoader

    init(
        perform: @escaping ReportContentPerformer,
        loadDetails: @escaping ReportTargetDetailsLoader
    ) {
        self.perform = perform
        self.loadDetailsHandler = loadDetails
    }

    @MainActor
    func loadDetails(for target: ReportContentTarget) async -> ReportTargetDetails? {
        await loadDetailsHandler(target.id)
    }

    /// Submits the report.  The reason is trimmed before sending, and an
    /// invalid reason never reaches the network.  `forwardToRemote` is only
    /// sent as `true` for targets known to be remote.
    @MainActor
    func submit(
        target: ReportContentTarget,
        reason: String,
        forwardToRemote: Bool,
        isRemote: Bool
    ) async -> ReportContentOutcome {
        guard ReportReasonPolicy.validity(of: reason) == .valid else {
            return .invalidReason
        }
        let mutation = HackersPub.ReportContentMutation(
            targetId: target.id,
            reason: ReportReasonPolicy.normalized(reason),
            forwardToRemote: .some(isRemote && forwardToRemote)
        )
        do {
            return try await perform(mutation)
        } catch {
            return .failed
        }
    }
}

