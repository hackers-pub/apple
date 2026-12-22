import Apollo
import ApolloAPI
import Foundation
@testable import HackersPub
import Testing

final class PushLifecycleEventLog: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []

    func append(_ event: String) {
        lock.lock()
        storage.append(event)
        lock.unlock()
    }

    var events: [String] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

@MainActor
final class FakePushSessionLifecycle: PushSessionLifecycleHandling {
    let log: PushLifecycleEventLog
    var hangsUnregister = false
    weak var manager: AuthManager?
    private(set) var unregisterTokens: [String] = []
    private(set) var liveTokensAtPreparation: [String?] = []
    private(set) var credentialsAtUnregister: [String?] = []
    private(set) var sessionEndedCount = 0

    init(log: PushLifecycleEventLog) {
        self.log = log
    }

    func prepareTargetRemoval(sessionToken: String) -> PushTargetRemoval {
        liveTokensAtPreparation.append(manager?.sessionToken)
        return { _ in
            self.unregisterTokens.append(sessionToken)
            self.credentialsAtUnregister.append(AuthRequestCredentialBinding.endedSessionToken)
            self.log.append("unregister:\(sessionToken)")
            if self.hangsUnregister {
                // Deliberately ignores the timeout; AuthManager must still bound the wait.
                try? await Task.sleep(for: .seconds(30))
                self.log.append("unregister-cancelled")
            }
        }
    }

    func sessionEnded() async {
        sessionEndedCount += 1
        log.append("ended")
    }
}

private actor PushTestRevokeGate {
    private var isHolding = false
    private var started = false
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var held: [CheckedContinuation<Void, Never>] = []

    func hold() { isHolding = true }

    func enter() async {
        started = true
        startWaiters.forEach { $0.resume() }
        startWaiters = []
        guard isHolding else { return }
        await withCheckedContinuation { held.append($0) }
    }

    func waitForStart() async {
        guard !started else { return }
        await withCheckedContinuation { startWaiters.append($0) }
    }

    func release() {
        isHolding = false
        held.forEach { $0.resume() }
        held = []
    }
}

/// Offline transport that records revocations in the shared event log.
private final class PushRecordingNetworkTransport: NetworkTransport, @unchecked Sendable {
    let log: PushLifecycleEventLog
    let gate = PushTestRevokeGate()

    init(log: PushLifecycleEventLog) {
        self.log = log
    }

    func send<Query: GraphQLQuery>(
        query _: Query,
        fetchBehavior _: FetchBehavior,
        requestConfiguration _: RequestConfiguration
    ) throws -> AsyncThrowingStream<GraphQLResponse<Query>, any Error> {
        AsyncThrowingStream { $0.finish(throwing: URLError(.notConnectedToInternet)) }
    }

    func send<Mutation: GraphQLMutation>(
        mutation: Mutation,
        requestConfiguration _: RequestConfiguration
    ) throws -> AsyncThrowingStream<GraphQLResponse<Mutation>, any Error> {
        if let revoke = mutation as? HackersPub.RevokeSessionMutation {
            log.append("revoke:\(revoke.sessionId)")
        }
        let gate = gate
        return AsyncThrowingStream { continuation in
            Task {
                await gate.enter()
                continuation.finish(throwing: URLError(.notConnectedToInternet))
            }
        }
    }
}

private actor PushTestInvalidationStore: SessionInvalidationStore {
    private var marker: SessionInvalidationMarker?

    func pendingMarker() -> SessionInvalidationMarker? { marker }
    func markPending(_ marker: SessionInvalidationMarker) { self.marker = marker }
    func clearPending(_ marker: SessionInvalidationMarker) {
        guard self.marker == marker else { return }
        self.marker = nil
    }

    func clearPending() { marker = nil }
}

@MainActor
struct AuthManagerPushLifecycleTests {
    private let log = PushLifecycleEventLog()

    private func makeManager(
        credentials: TestSessionCredentialStore,
        invalidations: PushTestInvalidationStore = PushTestInvalidationStore(),
        push: FakePushSessionLifecycle,
        transport: PushRecordingNetworkTransport? = nil,
        timeout: Duration = .seconds(3)
    ) -> AuthManager {
        let manager = AuthManager(
            client: ApolloClient(
                networkTransport: transport ?? PushRecordingNetworkTransport(log: log),
                store: ApolloStore(cache: InMemoryNormalizedCache())
            ),
            sessionCredentialStore: credentials,
            sessionInvalidationStore: invalidations,
            pushLifecycle: push,
            pushUnregisterTimeout: timeout
        )
        push.manager = manager
        return manager
    }

    @Test func signOutEndsTheSessionHereAndThenUnregistersAndRevokesWithItsToken() async {
        let credentials = TestSessionCredentialStore(values: ["sessionToken": "old-token"])
        await credentials.allowDeletes()
        let push = FakePushSessionLifecycle(log: log)
        let manager = makeManager(credentials: credentials, push: push)
        await manager.loadSession()

        await manager.signOut()

        #expect(log.events == ["ended", "unregister:old-token", "revoke:old-token"])
        #expect(push.liveTokensAtPreparation == ["old-token"])
        #expect(push.credentialsAtUnregister == ["old-token"])
        #expect(manager.sessionToken == nil)
        #expect(!manager.isAuthenticated)
        #expect(await credentials.value(for: "sessionToken") == nil)
    }

    @Test func aHangingUnregisterIsBoundedAndSignOutStillCompletes() async {
        let credentials = TestSessionCredentialStore(values: ["sessionToken": "old-token"])
        await credentials.allowDeletes()
        let push = FakePushSessionLifecycle(log: log)
        push.hangsUnregister = true
        let manager = makeManager(credentials: credentials, push: push, timeout: .milliseconds(50))
        await manager.loadSession()

        let started = ContinuousClock.now
        await manager.signOut()

        #expect(ContinuousClock.now - started < .seconds(10))
        #expect(log.events.starts(with: ["ended", "unregister:old-token"]))
        #expect(log.events.contains("revoke:old-token"))
        #expect(push.sessionEndedCount == 1)
        #expect(manager.sessionToken == nil)
        #expect(await credentials.value(for: "sessionToken") == nil)
    }

    @Test func serverInitiatedInvalidationCleansUpLocallyWithoutUnregistering() async {
        let credentials = TestSessionCredentialStore(values: ["sessionToken": "old-token"])
        await credentials.allowDeletes()
        let push = FakePushSessionLifecycle(log: log)
        let manager = makeManager(credentials: credentials, push: push)
        await manager.loadSession()

        await manager.invalidateLocalSession()

        #expect(push.unregisterTokens.isEmpty)
        #expect(push.sessionEndedCount == 1)
        #expect(!log.events.contains { $0.hasPrefix("revoke:") })
        #expect(manager.sessionToken == nil)
    }

    @Test func signOutWithoutATokenNeverUnregisters() async {
        let credentials = TestSessionCredentialStore(values: [:])
        await credentials.allowDeletes()
        let push = FakePushSessionLifecycle(log: log)
        let manager = makeManager(credentials: credentials, push: push)
        await manager.loadSession()

        await manager.signOut()

        #expect(push.unregisterTokens.isEmpty)
        #expect(!log.events.contains { $0.hasPrefix("revoke:") })
    }

    @Test func replayedDurableCleanupRepeatsTheIdempotentLocalCleanup() async {
        // Credential deletion fails, so the marker survives for the relaunch replay.
        let credentials = TestSessionCredentialStore(values: ["sessionToken": "stale-token"])
        let invalidations = PushTestInvalidationStore()
        let push = FakePushSessionLifecycle(log: log)
        let manager = makeManager(credentials: credentials, invalidations: invalidations, push: push)
        await manager.loadSession()
        await manager.invalidateLocalSession()
        #expect(push.sessionEndedCount == 1)
        #expect(await invalidations.pendingMarker() != nil)

        await credentials.allowDeletes()
        let relaunchedPush = FakePushSessionLifecycle(log: log)
        let relaunched = makeManager(credentials: credentials, invalidations: invalidations, push: relaunchedPush)
        await relaunched.loadSession()

        #expect(relaunchedPush.sessionEndedCount == 1)
        #expect(relaunchedPush.unregisterTokens.isEmpty)
        #expect(await invalidations.pendingMarker() == nil)
        #expect(relaunched.sessionToken == nil)
    }

    @Test func aReplacementSessionDuringSignOutKeepsItsOwnState() async throws {
        let credentials = TestSessionCredentialStore(values: ["sessionToken": "old-token"])
        await credentials.allowDeletes()
        let push = FakePushSessionLifecycle(log: log)
        let transport = PushRecordingNetworkTransport(log: log)
        let manager = makeManager(credentials: credentials, push: push, transport: transport)
        await manager.loadSession()
        await transport.gate.hold()

        let signOut = Task { @MainActor in await manager.signOut() }
        await transport.gate.waitForStart()
        try await manager.persistAndInstallSession("new-token")
        await transport.gate.release()
        await signOut.value

        #expect(push.unregisterTokens == ["old-token"])
        #expect(push.sessionEndedCount == 1)
        #expect(log.events.first == "ended")
        #expect(manager.sessionToken == "new-token")
    }
}
