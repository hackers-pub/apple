import Foundation

/// Writes one editor's recovery file: shortly after typing stops, and at once when asked.
/// Operations reach the store in order, so a removal always wins over the save before it.
@MainActor
final class RecoveryDraftAutosaver<Content: Codable & Equatable & Sendable> {
    typealias Draft = RecoveryDraft<Content>

    private let store: RecoveryDraftStore
    private let delay: Duration
    /// Whether the account is still the signed-in one. Checked again right before each write.
    private let isAccountCurrent: @MainActor (_ accountID: String) -> Bool

    private var key: RecoveryDraftKey?
    private var claim: RecoveryDraftClaim?
    private var isFinished = false
    private var pendingSave: Task<Void, Never>?
    private var lastOperation: Task<Void, Never>?

    init(
        store: RecoveryDraftStore,
        delay: Duration = .seconds(1),
        isAccountCurrent: @escaping @MainActor (_ accountID: String) -> Bool
    ) {
        self.store = store
        self.delay = delay
        self.isAccountCurrent = isAccountCurrent
    }

    /// Gets this editor a file under `key` and returns what an earlier, interrupted editor left in it.
    func open(_ key: RecoveryDraftKey) async -> Draft? {
        guard !isFinished else { return nil }
        let opened = await store.open(Content.self, for: key)
        self.key = key
        claim = opened.claim
        return opened.draft
    }

    /// `makeDraft` runs when the delay is over. It returns `nil` when there is nothing worth keeping.
    func schedule(_ makeDraft: @escaping @MainActor () -> Draft?) {
        pendingSave?.cancel()
        pendingSave = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            save(makeDraft())
        }
    }

    func save(_ draft: Draft?) {
        pendingSave?.cancel()
        guard !isFinished, let key, let claim else { return }
        guard let draft else {
            enqueue { await $0.remove(key, claim: claim) }
            return
        }
        enqueue { [isAccountCurrent] store in
            guard isAccountCurrent(key.accountID) else { return }
            await store.save(draft, for: key, claim: claim)
        }
    }

    /// Deletes the file and keeps going under another key, for a draft that now has a server ID.
    func move(to context: RecoveryDraftKey.Context) {
        guard let key else { return }
        save(nil)
        self.key = RecoveryDraftKey(accountID: key.accountID, context: context)
    }

    /// Deletes the file for good. Later saves do nothing.
    func finish() {
        save(nil)
        isFinished = true
    }

    func waitUntilIdle() async {
        await lastOperation?.value
    }

    private func enqueue(_ operation: @escaping @MainActor (RecoveryDraftStore) async -> Void) {
        let previous = lastOperation
        lastOperation = Task { [store] in
            await previous?.value
            await operation(store)
        }
    }
}
