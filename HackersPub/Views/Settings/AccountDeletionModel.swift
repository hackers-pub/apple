import Foundation
import Observation

/// Deletes an account once per request of the person. It never repeats the request by itself, and it
/// ends the local session only when the account is known to be gone.
@MainActor
@Observable
final class AccountDeletionModel {
    enum Phase: Equatable {
        case editing
        case deleting
        case refused(AccountDeletionRefusal)
        /// The account was certainly not deleted.
        case failed(UserFacingError)
        /// No answer arrived, so the account may have been deleted.
        case checking
        case uncertain
        /// The account was still there after a request without an answer. That request may still be running.
        case stillExists
        case deleted
    }

    let account: CachedAccountIdentity
    var typedUsername = ""
    private(set) var phase = Phase.editing

    @ObservationIgnored private let service: any AccountDeletionServicing
    /// Ties every request to the account on screen.
    @ObservationIgnored private let binding: AuthRequestCredentialBinding
    @ObservationIgnored private let onDeleted: @MainActor () async -> Void
    @ObservationIgnored private let onSessionRejected: @MainActor () async -> Void
    @ObservationIgnored private var hasUnansweredRequest = false

    init(
        account: CachedAccountIdentity,
        service: any AccountDeletionServicing,
        binding: AuthRequestCredentialBinding,
        onDeleted: @escaping @MainActor () async -> Void,
        onSessionRejected: @escaping @MainActor () async -> Void
    ) {
        self.account = account
        self.service = service
        self.binding = binding
        self.onDeleted = onDeleted
        self.onSessionRejected = onSessionRejected
    }

    var isBusy: Bool {
        phase == .deleting || phase == .checking
    }

    var canDelete: Bool {
        guard typedUsername.trimmingCharacters(in: .whitespacesAndNewlines) == account.username else { return false }
        switch phase {
        case .editing, .refused, .failed, .stillExists: return true
        // Find out first whether the last request worked.
        case .deleting, .checking, .uncertain, .deleted: return false
        }
    }

    /// The request outlives the screen, so a confirmed deletion always ends the session.
    func delete() async {
        guard canDelete else { return }
        phase = .deleting
        await Task { await self.sendRequest() }.value
    }

    /// Asks whether the account still exists. Safe to repeat.
    func checkAgain() async {
        guard phase == .uncertain || phase == .stillExists else { return }
        await Task { await self.check() }.value
    }

    private func sendRequest() async {
        do {
            try await bound { try await self.service.deleteAccount(id: self.account.id) }
            await finish()
        } catch let refusal as AccountDeletionRefusal {
            phase = .refused(refusal)
        } catch {
            if RequestDelivery.mayHaveSucceeded(after: error) {
                hasUnansweredRequest = true
                await check()
                return
            }
            let failure = UserFacingErrorMapper.map(error, context: .accountDeletion)
            guard failure.category == .signedOut else {
                phase = .failed(failure)
                return
            }
            if hasUnansweredRequest {
                // The earlier request may be the reason why the server no longer knows the session.
                await check()
            } else {
                phase = .failed(failure)
                await onSessionRejected()
            }
        }
    }

    private func check() async {
        phase = .checking
        do {
            if try await bound({ try await self.service.accountExists(id: self.account.id) }) {
                phase = .stillExists
            } else {
                await finish()
            }
        } catch {
            _ = UserFacingErrorMapper.map(error, context: .accountDeletion)
            phase = .uncertain
        }
    }

    private func finish() async {
        phase = .deleted
        await onDeleted()
    }

    private func bound<Result: Sendable>(
        _ operation: @MainActor () async throws -> Result
    ) async rethrows -> Result {
        // A rejection can mean that the account is gone, and then its drafts must go as well. So nobody
        // else may end the session as merely expired in the meantime.
        try await AuthRequestCredentialBinding.$handlesRejection.withValue(true) {
            try await AuthRequestCredentialBinding.$current.withValue(binding, operation: operation)
        }
    }
}
