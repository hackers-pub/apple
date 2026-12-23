import Apollo
import Foundation

struct UploadedMedium: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let nodeID: String?
    let url: String
    let type: String
    let width: Int?
    let height: Int?
}

/// A step of an upload whose answer lacked something. Only the log names it.
enum MediumUploadStage: Sendable {
    case start, upload, finish, mediumID, altText, attach, articleSource
}

/// Shown through `UserFacingErrorMapper`, which also logs the details.
enum MediumUploadError: Error {
    case invalidImage
    case invalidInput(String)
    case notAuthenticated
    case uploadTargetFailed(Int)
    case uploadTargetInvalid(Int)
    case fileTooLarge
    case missingPayload(MediumUploadStage)
    case checkpointExpired
    case checkpointCorrupt
    case checkpointPersistenceFailed
    case sessionChanged
    case server(String)
}

extension MediumUploadError: UserFacingErrorConvertible {
    var userFacingCategory: UserFacingError.Category {
        switch self {
        case .invalidImage:
            .unsupported
        case let .invalidInput(path):
            .invalidInput(field: path)
        case .notAuthenticated, .sessionChanged:
            .signedOut
        case .fileTooLarge:
            .tooLarge
        case let .uploadTargetFailed(status):
            switch status {
            case 408: .timedOut
            case 413: .tooLarge
            case 429, 500 ... 599: .serverBusy(retryAfter: nil)
            // A storage refusal says nothing about the signed-in account.
            default: .unknown
            }
        case .uploadTargetInvalid, .missingPayload, .checkpointExpired, .checkpointCorrupt,
             .checkpointPersistenceFailed, .server:
            .unknown
        }
    }
}

actor MediumUploadService {
    typealias UploadWaiter = CheckedContinuation<UploadedMedium, any Error>

    enum FlightCompletion {
        case success(UploadedMedium)
        case failure(any Error)
    }

    struct InFlightUpload {
        var waiters: [UUID: UploadWaiter] = [:]
        var cancellationsBeforeRegistration: Set<UUID> = []
    }

    static let shared = MediumUploadService()

    let client: ApolloClient
    private let session: URLSession
    let checkpointStore: any MediumUploadCheckpointStore
    let scopeProvider: any MediumUploadScopeProviding
    let clock: any MediumUploadClock
    var inFlightUploads: [MediumUploadCheckpointKey: InFlightUpload] = [:]

    init(
        client: ApolloClient = apolloClient,
        session: URLSession = .shared,
        checkpointStore: (any MediumUploadCheckpointStore)? = nil,
        scopeProvider: any MediumUploadScopeProviding = LiveMediumUploadScopeProvider(),
        clock: any MediumUploadClock = SystemMediumUploadClock()
    ) {
        self.client = client
        self.session = session
        self.checkpointStore = checkpointStore ?? FileMediumUploadCheckpointStore(clock: clock)
        self.scopeProvider = scopeProvider
        self.clock = clock
    }

    func uploadImageData(_ data: Data) async throws -> UploadedMedium {
        let prepared = try Self.payloadForUpload(of: data)
        let contentLength = try Self.validatedContentLength(for: prepared.data)
        let scope = try await scopeProvider.currentScope()
        guard scope.isValid else {
            throw MediumUploadError.notAuthenticated
        }
        let checkpointKey = MediumUploadCheckpointKey(
            scope: scope,
            contentType: prepared.contentType,
            data: prepared.data
        )
        try Task.checkCancellation()

        if inFlightUploads[checkpointKey] != nil {
            return try await waitForInFlightUpload(key: checkpointKey)
        }
        inFlightUploads[checkpointKey] = InFlightUpload()

        do {
            let medium = try await performUpload(
                prepared: prepared,
                contentLength: contentLength,
                scope: scope,
                checkpointKey: checkpointKey
            )
            completeFlight(key: checkpointKey, completion: .success(medium))
            return medium
        } catch {
            completeFlight(key: checkpointKey, completion: .failure(error))
            throw error
        }
    }

    /// The bytes an upload of `data` sends. Every upload goes through here, stripped before or not.
    static func payloadForUpload(of data: Data) throws -> ImagePayload {
        do {
            return try ImagePayloadPolicy.uploadPayload(from: data)
        } catch ImagePayloadError.tooManyPixels, ImagePayloadError.tooManyBytes {
            throw MediumUploadError.fileTooLarge
        } catch {
            throw MediumUploadError.invalidImage
        }
    }

    private static func validatedContentLength(for data: Data) throws -> Int32 {
        guard let contentLength = MediumUploadRetryPolicy.contentLength(for: data.count) else {
            throw MediumUploadError.fileTooLarge
        }
        return contentLength
    }

    /// `LiveMediumUploadScopeProvider` derives the scope from the session token, so the live token
    /// belongs to `scope` exactly when it maps to the same scope.
    static func credentialBinding(
        for scope: MediumUploadCheckpointScope
    ) -> AuthRequestCredentialBinding {
        // The caller may have bound the upload to the account that started it. The live session can
        // already be another one here, so that check has to pass as well.
        let callerBinding = AuthRequestCredentialBinding.current
        return AuthRequestCredentialBinding { liveToken in
            guard let liveToken else {
                throw MediumUploadError.notAuthenticated
            }
            guard MediumUploadCheckpointScope(accountOrSessionIdentifier: liveToken) == scope else {
                throw MediumUploadError.sessionChanged
            }
            try callerBinding?.validate(liveToken)
        }
    }

    /// A finish refused by the request binding was never sent; the owning account can resume it.
    static func isUnsentAfterSessionChange(_ error: any Error) -> Bool {
        if case MediumUploadError.sessionChanged = error {
            return true
        }
        return false
    }

    func finishUpload(id: String) async throws -> UploadedMedium {
        for attempt in 0 ..< MediumUploadRetryPolicy.maximumAttempts {
            try Task.checkCancellation()

            do {
                return try await finishUploadAttempt(id: id)
            } catch {
                guard !Task.isCancelled,
                      !(error is CancellationError),
                      MediumUploadRetryPolicy.shouldRetryFinish(error: error, attempt: attempt)
                else {
                    throw error
                }
                try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 250_000_000)
            }
        }

        throw MediumUploadError.missingPayload(.finish)
    }

    private func finishUploadAttempt(id: String) async throws -> UploadedMedium {
        let finishResponse = try await client.perform(
            mutation: HackersPub.FinishMediumUploadMutation(uploadId: id)
        )
        if let error = finishResponse.errors?.first {
            throw MediumUploadError.server(error.localizedDescription)
        }
        let finish = finishResponse.data?.finishMediumUpload
        if let invalidInput = finish?.asInvalidInputError {
            throw MediumUploadError.invalidInput(invalidInput.inputPath)
        }
        if finish?.asNotAuthenticatedError != nil {
            throw MediumUploadError.notAuthenticated
        }
        guard let medium = finish?.asFinishMediumUploadPayload?.medium else {
            throw MediumUploadError.missingPayload(.finish)
        }
        return UploadedMedium(
            id: medium.uuid,
            nodeID: medium.id,
            url: medium.url,
            type: medium.type,
            width: medium.width,
            height: medium.height
        )
    }

    func generateAltText(
        mediumNodeID: String,
        language: String,
        context: String?
    ) async throws -> String {
        let trimmedContext = context?.trimmingCharacters(in: .whitespacesAndNewlines)
        let response = try await client.fetch(
            query: HackersPub.GeneratedAltTextQuery(
                id: mediumNodeID,
                language: language,
                context: trimmedContext.flatMap { $0.isEmpty ? nil : .some($0) } ?? .none
            ),
            cachePolicy: .networkOnly
        )
        if let error = response.errors?.first {
            throw MediumUploadError.server(error.localizedDescription)
        }
        guard let generated = response.data?.node?.asMedium?.generatedAltText?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !generated.isEmpty
        else {
            throw MediumUploadError.missingPayload(.altText)
        }
        return generated
    }

    func putUploadBody(
        _ data: Data,
        to url: URL,
        method: String,
        headers: [(String, String)],
        contentType: String,
        beforeAttempt: (() async throws -> Void)? = nil
    ) async throws {
        for attempt in 0 ..< MediumUploadRetryPolicy.maximumAttempts {
            do {
                if let beforeAttempt {
                    try await beforeAttempt()
                }
                var request = URLRequest(url: url)
                request.httpMethod = method
                for (name, value) in headers {
                    request.setValue(value, forHTTPHeaderField: name)
                }
                if request.value(forHTTPHeaderField: "Content-Type") == nil {
                    request.setValue(contentType, forHTTPHeaderField: "Content-Type")
                }
                request.setValue(String(data.count), forHTTPHeaderField: "Content-Length")

                let (_, response) = try await session.upload(for: request, from: data)
                guard let httpResponse = response as? HTTPURLResponse else {
                    throw MediumUploadError.missingPayload(.upload)
                }
                guard (200 ..< 300).contains(httpResponse.statusCode) else {
                    throw MediumUploadError.uploadTargetFailed(httpResponse.statusCode)
                }
                return
            } catch {
                guard MediumUploadRetryPolicy.shouldRetry(error: error, attempt: attempt) else {
                    throw error
                }
                try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 250_000_000)
            }
        }

        throw MediumUploadError.missingPayload(.upload)
    }
}
