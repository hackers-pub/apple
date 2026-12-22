import Apollo
import Foundation
import OSLog

private let checkpointLogger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "pub.hackers.HackersPub",
    category: "medium-upload"
)

/// Checkpoints only save work after an interruption. Failing to read, write or delete one costs a
/// repeated upload later, so it never stops the upload that is running.
extension MediumUploadService {
    func performUpload(
        prepared: ImagePayload,
        contentLength: Int32,
        scope: MediumUploadCheckpointScope,
        checkpointKey: MediumUploadCheckpointKey
    ) async throws -> UploadedMedium {
        // Every GraphQL request of this upload (start, restart, finish) must carry the credential
        // that owns `scope`; a request issued after an account switch fails before it is sent.
        try await AuthRequestCredentialBinding.$current.withValue(Self.credentialBinding(for: scope)) {
            let checkpoint = try await loadValidOrFreshCheckpoint(
                prepared: prepared,
                contentLength: contentLength,
                scope: scope,
                checkpointKey: checkpointKey
            )

            return try await resumeUpload(checkpoint, prepared: prepared)
        }
    }

    private func loadValidOrFreshCheckpoint(
        prepared: ImagePayload,
        contentLength: Int32,
        scope: MediumUploadCheckpointScope,
        checkpointKey: MediumUploadCheckpointKey
    ) async throws -> MediumUploadCheckpoint {
        if let persisted = try await loadCheckpoint(for: checkpointKey) {
            do {
                return try await validatedCheckpoint(persisted)
            } catch MediumUploadError.checkpointExpired {
                // Expired checkpoint was removed by validatedCheckpoint; restart once, bound to the
                // session that owns `checkpointKey`. The request binding keeps the start mutation off
                // another account's credential; these checks also skip a doomed request and refuse to
                // save a target when the session switched while the start response was in flight.
                try await ensureScopeUnchanged(scope)
                return try await startUpload(
                    prepared: prepared,
                    contentLength: contentLength,
                    checkpointKey: checkpointKey,
                    beforeSave: { [self] in
                        try await ensureScopeUnchanged(scope)
                    }
                )
            }
        }

        return try await startUpload(
            prepared: prepared,
            contentLength: contentLength,
            checkpointKey: checkpointKey
        )
    }

    private func startUpload(
        prepared: ImagePayload,
        contentLength: Int32,
        checkpointKey: MediumUploadCheckpointKey,
        beforeSave: (() async throws -> Void)? = nil
    ) async throws -> MediumUploadCheckpoint {
        try Task.checkCancellation()
        let startResponse = try await client.perform(
            mutation: HackersPub.StartMediumUploadMutation(
                contentType: prepared.contentType,
                contentLength: contentLength
            )
        )
        if let error = startResponse.errors?.first {
            throw MediumUploadError.server(error.localizedDescription)
        }

        let upload = startResponse.data?.startMediumUpload
        if let invalidInput = upload?.asInvalidInputError {
            throw MediumUploadError.invalidInput(invalidInput.inputPath)
        }
        if upload?.asNotAuthenticatedError != nil {
            throw MediumUploadError.notAuthenticated
        }
        guard let payload = upload?.asStartMediumUploadPayload,
              let uploadURL = URL(string: payload.uploadUrl),
              let expiresAt = parseExpiry(payload.expires)
        else {
            throw MediumUploadError.missingPayload("start")
        }

        let checkpoint = MediumUploadCheckpoint(
            key: checkpointKey,
            uploadID: payload.uploadId,
            uploadURL: uploadURL,
            method: payload.method,
            headers: payload.headers.map {
                MediumUploadCheckpointHeader(name: $0.name, value: $0.value)
            },
            expiresAt: expiresAt,
            state: .started
        )
        try validateActiveCheckpoint(checkpoint)
        if let beforeSave {
            try await beforeSave()
        }
        await saveCheckpoint(checkpoint)
        return checkpoint
    }

    private func ensureScopeUnchanged(_ expected: MediumUploadCheckpointScope) async throws {
        try Task.checkCancellation()
        let current = try await scopeProvider.currentScope()
        guard current.isValid, current == expected else {
            throw MediumUploadError.sessionChanged
        }
    }

    private func resumeUpload(
        _ persistedCheckpoint: MediumUploadCheckpoint,
        prepared: ImagePayload
    ) async throws -> UploadedMedium {
        var checkpoint = persistedCheckpoint

        if checkpoint.state == .completed {
            return try await replayCompletedCheckpoint(checkpoint)
        }

        if checkpoint.state == .started || checkpoint.state == .uploading {
            checkpoint.state = .uploading
            await saveCheckpoint(checkpoint)
            let uploadingCheckpoint = checkpoint
            do {
                try await putUploadBody(
                    prepared.data,
                    to: checkpoint.uploadURL,
                    method: checkpoint.method,
                    headers: checkpoint.headers.map { ($0.name, $0.value) },
                    contentType: prepared.contentType,
                    beforeAttempt: { [self] in
                        try await validateActiveCheckpointBeforePUT(uploadingCheckpoint)
                    }
                )
            } catch {
                if let status = MediumUploadRetryPolicy.nonReusableUploadTargetStatus(for: error) {
                    await discardCheckpoint(for: checkpoint.key)
                    throw MediumUploadError.uploadTargetInvalid(status)
                }
                throw error
            }
            checkpoint.state = .uploaded
            await saveCheckpoint(checkpoint)
        }

        if checkpoint.state == .uploaded {
            checkpoint.state = .finishPending
            await saveCheckpoint(checkpoint)
        }

        guard checkpoint.state == .finishPending else {
            throw MediumUploadError.checkpointCorrupt
        }

        return try await finishPendingCheckpoint(&checkpoint)
    }

    private func finishPendingCheckpoint(
        _ checkpoint: inout MediumUploadCheckpoint
    ) async throws -> UploadedMedium {
        let medium: UploadedMedium
        do {
            medium = try await finishUpload(id: checkpoint.uploadID)
        } catch {
            let shouldRetain = Task.isCancelled
                || (error as? URLError)?.code == .cancelled
                || MediumUploadRetryPolicy.shouldRetainPendingFinish(after: error)
                || Self.isUnsentAfterSessionChange(error)
            if !shouldRetain {
                await discardCheckpoint(for: checkpoint.key)
            }
            throw error
        }

        checkpoint.state = .completed
        checkpoint.completedMedium = medium
        // The completed state only matters if the removal right after it fails.
        await saveCheckpoint(checkpoint)
        await discardCheckpoint(for: checkpoint.key)
        return medium
    }

    private func validatedCheckpoint(
        _ checkpoint: MediumUploadCheckpoint
    ) async throws -> MediumUploadCheckpoint {
        do {
            if checkpoint.state == .completed {
                try validateCompletedCheckpoint(checkpoint)
            } else {
                try validateActiveCheckpoint(checkpoint)
            }
            return checkpoint
        } catch let error as MediumUploadError {
            switch error {
            case .checkpointExpired:
                await discardCheckpoint(for: checkpoint.key)
            case .checkpointCorrupt:
                try await removeCheckpoint(for: checkpoint.key)
            default:
                break
            }
            throw error
        }
    }

    private func validateCompletedCheckpoint(_ checkpoint: MediumUploadCheckpoint) throws {
        guard checkpoint.key.version == MediumUploadCheckpointKey.currentVersion,
              let medium = checkpoint.completedMedium,
              !medium.id.isEmpty,
              !medium.url.isEmpty,
              !medium.type.isEmpty
        else {
            throw MediumUploadError.checkpointCorrupt
        }
    }

    private func validateActiveCheckpoint(_ checkpoint: MediumUploadCheckpoint) throws {
        guard checkpoint.key.version == MediumUploadCheckpointKey.currentVersion,
              !checkpoint.uploadID.isEmpty,
              checkpoint.uploadURL.scheme?.lowercased() == "https"
              // A local test server signs plain-HTTP uploads to itself.
              || AppOrigin.current.contains(checkpoint.uploadURL),
              checkpoint.uploadURL.host?.isEmpty == false,
              checkpoint.method == "PUT"
        else {
            throw MediumUploadError.checkpointCorrupt
        }

        guard checkpoint.expiresAt > clock.now() else {
            throw MediumUploadError.checkpointExpired
        }
    }

    private func validateActiveCheckpointBeforePUT(
        _ checkpoint: MediumUploadCheckpoint
    ) async throws {
        do {
            try validateActiveCheckpoint(checkpoint)
        } catch let error as MediumUploadError {
            if case .checkpointExpired = error {
                await discardCheckpoint(for: checkpoint.key)
            }
            throw error
        }
    }

    private func loadCheckpoint(
        for key: MediumUploadCheckpointKey
    ) async throws -> MediumUploadCheckpoint? {
        do {
            return try await checkpointStore.loadCheckpoint(for: key)
        } catch let error as MediumUploadCheckpointStoreError {
            switch error {
            case .corruptData, .unsupportedVersion:
                throw MediumUploadError.checkpointCorrupt
            case .readFailed, .writeFailed:
                break
            }
        } catch {
            // Handled below like any other unreadable checkpoint.
        }
        checkpointLogger.error("Unable to read the upload checkpoint; starting a new upload")
        return nil
    }

    private func saveCheckpoint(_ checkpoint: MediumUploadCheckpoint) async {
        do {
            try await checkpointStore.saveCheckpoint(checkpoint)
        } catch {
            checkpointLogger.error("Unable to save the upload checkpoint; the upload continues")
        }
    }

    private func removeCheckpoint(for key: MediumUploadCheckpointKey) async throws {
        do {
            try await checkpointStore.removeCheckpoint(for: key)
        } catch {
            checkpointLogger.error("Unable to remove the upload checkpoint")
            throw MediumUploadError.checkpointPersistenceFailed
        }
    }

    private func replayCompletedCheckpoint(
        _ checkpoint: MediumUploadCheckpoint
    ) async throws -> UploadedMedium {
        guard let medium = checkpoint.completedMedium else {
            throw MediumUploadError.checkpointCorrupt
        }
        await discardCheckpoint(for: checkpoint.key)
        return medium
    }

    private func discardCheckpoint(for key: MediumUploadCheckpointKey) async {
        do {
            try await checkpointStore.removeCheckpoint(for: key)
        } catch {
            checkpointLogger.error("Unable to remove the upload checkpoint; the next upload replaces it")
        }
    }

    private func parseExpiry(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: value) {
            return date
        }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value)
    }

    func waitForInFlightUpload(
        key: MediumUploadCheckpointKey
    ) async throws -> UploadedMedium {
        let waiterID = UUID()
        let medium: UploadedMedium = try await withTaskCancellationHandler(operation: {
            let wasAlreadyCancelled = Task.isCancelled
            return try await withCheckedThrowingContinuation { continuation in
                registerInFlightWaiter(
                    continuation,
                    id: waiterID,
                    key: key,
                    wasAlreadyCancelled: wasAlreadyCancelled
                )
            }
        }, onCancel: {
            Task {
                await self.cancelInFlightWaiter(id: waiterID, key: key)
            }
        })
        try Task.checkCancellation()
        return medium
    }

    private func registerInFlightWaiter(
        _ continuation: UploadWaiter,
        id: UUID,
        key: MediumUploadCheckpointKey,
        wasAlreadyCancelled: Bool
    ) {
        guard var flight = inFlightUploads[key] else {
            continuation.resume(throwing: MediumUploadError.checkpointCorrupt)
            return
        }

        let cancellationArrivedFirst = flight.cancellationsBeforeRegistration.remove(id) != nil
        guard !wasAlreadyCancelled, !cancellationArrivedFirst else {
            inFlightUploads[key] = flight
            continuation.resume(throwing: CancellationError())
            return
        }

        flight.waiters[id] = continuation
        inFlightUploads[key] = flight
    }

    private func cancelInFlightWaiter(
        id: UUID,
        key: MediumUploadCheckpointKey
    ) {
        guard var flight = inFlightUploads[key] else { return }

        if let waiter = flight.waiters.removeValue(forKey: id) {
            inFlightUploads[key] = flight
            waiter.resume(throwing: CancellationError())
        } else {
            flight.cancellationsBeforeRegistration.insert(id)
            inFlightUploads[key] = flight
        }
    }

    func completeFlight(
        key: MediumUploadCheckpointKey,
        completion: FlightCompletion
    ) {
        guard let flight = inFlightUploads.removeValue(forKey: key) else { return }
        for waiter in flight.waiters.values {
            switch completion {
            case let .success(medium):
                waiter.resume(returning: medium)
            case let .failure(error):
                waiter.resume(throwing: error)
            }
        }
    }

    func inFlightWaiterCount(for key: MediumUploadCheckpointKey) -> Int {
        inFlightUploads[key]?.waiters.count ?? 0
    }
}
