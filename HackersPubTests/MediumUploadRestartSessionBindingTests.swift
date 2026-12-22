import Foundation
@testable import HackersPub
import Testing

/// Scope provider whose live session can change mid-upload, standing in for AuthManager.
private final class SwitchableMediumUploadScopeProvider: MediumUploadScopeProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var identifier: String?
    private var switchAfterRequests: (count: Int, identifier: String?)?
    private var requestCount = 0

    init(_ identifier: String) {
        self.identifier = identifier
    }

    func switchSession(to identifier: String?) {
        lock.lock()
        self.identifier = identifier
        lock.unlock()
    }

    /// Serves the current session for the first `count` requests, then `identifier`.
    func switchSession(afterRequests count: Int, to identifier: String?) {
        lock.lock()
        switchAfterRequests = (count, identifier)
        lock.unlock()
    }

    func currentScope() async throws -> MediumUploadCheckpointScope {
        let current = lock.withLock {
            requestCount += 1
            if let pending = switchAfterRequests, requestCount > pending.count {
                identifier = pending.identifier
                switchAfterRequests = nil
            }
            return identifier
        }
        guard let current else {
            throw MediumUploadError.notAuthenticated
        }
        return MediumUploadCheckpointScope(accountOrSessionIdentifier: current)
    }
}

/// Switches the live session while the expired checkpoint is being removed.
private actor SessionSwitchingOnRemoveCheckpointStore: MediumUploadCheckpointStore {
    private let underlying: any MediumUploadCheckpointStore
    private let provider: SwitchableMediumUploadScopeProvider
    private let nextIdentifier: String?

    init(
        underlying: any MediumUploadCheckpointStore,
        provider: SwitchableMediumUploadScopeProvider,
        nextIdentifier: String?
    ) {
        self.underlying = underlying
        self.provider = provider
        self.nextIdentifier = nextIdentifier
    }

    func loadCheckpoint(for key: MediumUploadCheckpointKey) async throws -> MediumUploadCheckpoint? {
        try await underlying.loadCheckpoint(for: key)
    }

    func saveCheckpoint(_ checkpoint: MediumUploadCheckpoint) async throws {
        try await underlying.saveCheckpoint(checkpoint)
    }

    func removeCheckpoint(for key: MediumUploadCheckpointKey) async throws {
        try await underlying.removeCheckpoint(for: key)
        provider.switchSession(to: nextIdentifier)
    }
}

@Suite(.serialized)
struct MediumUploadRestartSessionBindingTests {
    @Test
    func sessionSwitchDuringExpiredCheckpointRemovalAbortsWithoutStartRequest() async throws {
        let fixture = MediumUploadCheckpointFixture(finishSteps: [.success])
        let data = try checkpointTestImageData()
        let keyA = try fixture.checkpointKey(data: data, scopeIdentifier: "session-a")
        let keyB = try fixture.checkpointKey(data: data, scopeIdentifier: "session-b")
        try await fixture.makeStore().saveCheckpoint(expiredCheckpoint(key: keyA))
        let provider = SwitchableMediumUploadScopeProvider("session-a")
        let store = SessionSwitchingOnRemoveCheckpointStore(
            underlying: fixture.makeStore(),
            provider: provider,
            nextIdentifier: "session-b"
        )

        await expectSessionChanged {
            _ = try await fixture.makeService(scopeProvider: provider, checkpointStore: store)
                .uploadImageData(data)
        }

        #expect(fixture.transport.snapshot().startRequests == 0)
        #expect(await fixture.controller.snapshotRequestCount() == 0)
        #expect(fixture.transport.snapshot().finishUploadIDs.isEmpty)
        #expect(try await fixture.makeStore().loadCheckpoint(for: keyA) == nil)
        #expect(try await fixture.makeStore().loadCheckpoint(for: keyB) == nil)
    }

    @Test
    func signOutDuringExpiredCheckpointRemovalAbortsWithoutStartRequest() async throws {
        let fixture = MediumUploadCheckpointFixture(finishSteps: [.success])
        let data = try checkpointTestImageData()
        let keyA = try fixture.checkpointKey(data: data, scopeIdentifier: "session-a")
        try await fixture.makeStore().saveCheckpoint(expiredCheckpoint(key: keyA))
        let provider = SwitchableMediumUploadScopeProvider("session-a")
        let store = SessionSwitchingOnRemoveCheckpointStore(
            underlying: fixture.makeStore(),
            provider: provider,
            nextIdentifier: nil
        )

        do {
            _ = try await fixture.makeService(scopeProvider: provider, checkpointStore: store)
                .uploadImageData(data)
            Issue.record("Expected the restart to stop after sign-out")
        } catch let error as MediumUploadError {
            guard case .notAuthenticated = error else {
                Issue.record("Expected notAuthenticated, received \(error)")
                return
            }
        }

        #expect(fixture.transport.snapshot().startRequests == 0)
        #expect(await fixture.controller.snapshotRequestCount() == 0)
        #expect(try await fixture.makeStore().loadCheckpoint(for: keyA) == nil)
    }

    @Test
    func sessionSwitchDuringRestartStartRequestDoesNotSaveTargetUnderOriginalKey() async throws {
        let fixture = MediumUploadCheckpointFixture(finishSteps: [.success])
        let data = try checkpointTestImageData()
        let keyA = try fixture.checkpointKey(data: data, scopeIdentifier: "session-a")
        let keyB = try fixture.checkpointKey(data: data, scopeIdentifier: "session-b")
        let store = fixture.makeStore()
        try await store.saveCheckpoint(expiredCheckpoint(key: keyA))
        let provider = SwitchableMediumUploadScopeProvider("session-a")
        // Request 1 captures the scope and request 2 binds the restart before startUpload;
        // the session changes while the start request is in flight.
        provider.switchSession(afterRequests: 2, to: "session-b")

        await expectSessionChanged {
            _ = try await fixture.makeService(scopeProvider: provider).uploadImageData(data)
        }

        #expect(fixture.transport.snapshot().startRequests == 1)
        #expect(await fixture.controller.snapshotRequestCount() == 0)
        #expect(fixture.transport.snapshot().finishUploadIDs.isEmpty)
        #expect(try await store.loadCheckpoint(for: keyA) == nil)
        #expect(try await store.loadCheckpoint(for: keyB) == nil)
    }

    @Test
    func unchangedSessionStillRestartsExpiredCheckpointOnce() async throws {
        let fixture = MediumUploadCheckpointFixture(finishSteps: [.success])
        let data = try checkpointTestImageData()
        let keyA = try fixture.checkpointKey(data: data, scopeIdentifier: "session-a")
        try await fixture.makeStore().saveCheckpoint(expiredCheckpoint(key: keyA))
        let provider = SwitchableMediumUploadScopeProvider("session-a")
        let store = SessionSwitchingOnRemoveCheckpointStore(
            underlying: fixture.makeStore(),
            provider: provider,
            nextIdentifier: "session-a"
        )

        let medium = try await fixture.makeService(scopeProvider: provider, checkpointStore: store)
            .uploadImageData(data)

        #expect(medium.id == "medium-upload-1")
        #expect(fixture.transport.snapshot().startRequests == 1)
        #expect(await fixture.controller.snapshotRequestCount() == 1)
        #expect(fixture.transport.snapshot().finishUploadIDs == ["upload-1"])
        #expect(try await fixture.makeStore().loadCheckpoint(for: keyA) == nil)
    }

    private func expiredCheckpoint(key: MediumUploadCheckpointKey) throws -> MediumUploadCheckpoint {
        try MediumUploadCheckpoint(
            key: key,
            uploadID: "expired-upload",
            uploadURL: #require(URL(string: "https://expired.example/upload")),
            method: "PUT",
            headers: [],
            expiresAt: .distantPast,
            state: .finishPending
        )
    }

    private func expectSessionChanged(_ operation: () async throws -> Void) async {
        do {
            try await operation()
            Issue.record("Expected the restart to abort after the session changed")
        } catch let error as MediumUploadError {
            guard case .sessionChanged = error else {
                Issue.record("Expected sessionChanged, received \(error)")
                return
            }
        } catch {
            Issue.record("Expected sessionChanged, received \(error)")
        }
    }
}

