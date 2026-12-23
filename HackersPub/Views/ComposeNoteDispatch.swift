@preconcurrency import Apollo
import Foundation

struct CreateNoteDispatchRequest {
    let content: String
    let language: String
    let visibility: GraphQLEnum<HackersPub.PostVisibility>
    let quotePolicy: GraphQLEnum<HackersPub.QuotePolicy>
    let media: [HackersPub.CreateNoteMediumInput]
    let replyTargetID: String?
    let quotedPostID: String?

    var mutation: HackersPub.CreateNoteMutation {
        HackersPub.CreateNoteMutation(
            content: content,
            language: language,
            visibility: visibility,
            media: media.isEmpty ? [] : .some(media),
            replyTargetId: replyTargetID.map(GraphQLNullable.some) ?? .none,
            quotedPostId: quotedPostID.map(GraphQLNullable.some) ?? .none,
            quotePolicy: .some(quotePolicy)
        )
    }
}

enum CreateNoteDispatchOutcome: Equatable {
    case created(id: String)
    case invalidInput(path: String)
    case notAuthenticated
    case failed
}

enum ComposeNoteDispatchError: LocalizedError, Equatable {
    case unsupportedVisibility
    /// No answer arrived, so the note may exist. Sending it again could post it twice.
    case unconfirmed

    var errorDescription: String? {
        switch self {
        case .unsupportedVisibility:
            NSLocalizedString("compose.reply.contextUnavailable", comment: "Reply context unavailable")
        case .unconfirmed:
            NSLocalizedString("compose.unconfirmed.message", comment: "The note may have been posted")
        }
    }
}

typealias CreateNoteMutationPerformer = @MainActor (
    HackersPub.CreateNoteMutation
) async throws -> CreateNoteDispatchOutcome

final class ComposeNoteDispatcher: Sendable {
    static let live = ComposeNoteDispatcher { mutation in
        let response = try await apolloClient.perform(mutation: mutation)

        guard let result = response.data?.createNote else {
            throw response.errors.map(ServiceResponseError.graphQL) ?? .unexpectedResponse
        }
        if let payload = result.asCreateNotePayload {
            return .created(id: payload.note.id)
        }
        if let invalidInput = result.asInvalidInputError {
            return .invalidInput(path: invalidInput.inputPath)
        }
        if result.asNotAuthenticatedError != nil {
            return .notAuthenticated
        }
        if result.asActorSuspendedError != nil || result.asOrganizationPermissionError != nil {
            throw ServiceResponseError.notAllowed
        }
        return .failed
    }

    private let perform: CreateNoteMutationPerformer

    init(perform: @escaping CreateNoteMutationPerformer) {
        self.perform = perform
    }

    @MainActor
    func submit(
        _ request: CreateNoteDispatchRequest
    ) async throws -> CreateNoteDispatchOutcome {
        guard isSupportedCreateNoteVisibility(request.visibility) else {
            throw ComposeNoteDispatchError.unsupportedVisibility
        }
        do {
            return try await perform(request.mutation)
        } catch where RequestDelivery.mayHaveSucceeded(after: error) {
            _ = UserFacingErrorMapper.map(error, context: .compose) // Logs it.
            throw ComposeNoteDispatchError.unconfirmed
        }
    }
}

enum ComposeInputErrorMapper {
    static func localizationKey(for inputPath: String) -> String {
        let normalizedPath = inputPath.lowercased()

        if normalizedPath.contains("content") {
            return "compose.error.invalidContent"
        }
        if normalizedPath.contains("language") {
            return "compose.error.invalidLanguage"
        }
        if normalizedPath.contains("visibility") {
            return "compose.error.invalidVisibility"
        }
        if normalizedPath.contains("media") {
            return "compose.error.invalidMedia"
        }

        return "compose.error.invalidInput"
    }

    static func message(for inputPath: String) -> String {
        NSLocalizedString(
            localizationKey(for: inputPath),
            comment: "Create note invalid input error"
        )
    }
}
