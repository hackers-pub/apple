// swiftlint:disable file_length
import Apollo
import ApolloAPI
import Foundation
@testable import HackersPub
import Testing

private actor PasskeyLifecycleCredentialStore: SessionCredentialStore {
    private var values: [String: String]

    init(values: [String: String]) {
        self.values = values
    }

    func save(key: String, value: String) async throws {
        values[key] = value
    }

    func get(key: String) async throws -> String? {
        values[key]
    }

    func delete(key: String) async throws {
        values[key] = nil
    }

    func delete(key: String, matchingValue: String) async throws -> Bool {
        guard values[key] == matchingValue else { return false }
        values[key] = nil
        return true
    }

    func value(for key: String) -> String? {
        values[key]
    }
}

private actor PasskeyLifecycleInvalidationStore: SessionInvalidationStore {
    private var marker: SessionInvalidationMarker?

    func pendingMarker() -> SessionInvalidationMarker? {
        marker
    }

    func markPending(_ marker: SessionInvalidationMarker) {
        self.marker = marker
    }

    func clearPending(_ marker: SessionInvalidationMarker) {
        guard self.marker == marker else { return }
        self.marker = nil
    }

    func clearPending() {
        marker = nil
    }
}

private final class PasskeyLifecycleNetworkTransport: NetworkTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var passkeyRequests = 0
    private var passkeyCursors: [String?] = []

    func send<Query: GraphQLQuery>(
        query: Query,
        fetchBehavior _: FetchBehavior,
        requestConfiguration _: RequestConfiguration
    ) throws -> AsyncThrowingStream<GraphQLResponse<Query>, any Error> {
        if Query.operationName == HackersPub.ViewerQuery.operationName {
            return failingStream(URLError(.notConnectedToInternet))
        }

        if Query.operationName == HackersPub.ViewerPasskeysQuery.operationName {
            let cursor = (query as? HackersPub.ViewerPasskeysQuery)?.after.unwrapped
            lock.lock()
            passkeyRequests += 1
            let requestNumber = passkeyRequests
            passkeyCursors.append(cursor)
            lock.unlock()

            switch requestNumber {
            case 1:
                return responseStream(
                    data: passkeyResponse(
                        id: "passkey-1",
                        hasNextPage: true,
                        endCursor: "page-1"
                    )
                )
            case 2:
                return responseStream(
                    data: passkeyResponse(
                        id: "passkey-2",
                        hasNextPage: false,
                        endCursor: nil
                    )
                )
            default:
                return failingStream(CancellationError())
            }
        }

        return failingStream(URLError(.unsupportedURL))
    }

    func send<Mutation: GraphQLMutation>(
        mutation _: Mutation,
        requestConfiguration _: RequestConfiguration
    ) throws -> AsyncThrowingStream<GraphQLResponse<Mutation>, any Error> {
        failingStream(URLError(.unsupportedURL))
    }

    private func responseStream<Query: GraphQLQuery>(
        data: [String: Any]
    ) -> AsyncThrowingStream<GraphQLResponse<Query>, any Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    let responseData = try await Query.Data(data: data)
                    continuation.yield(
                        GraphQLResponse(
                            data: responseData,
                            extensions: nil,
                            errors: nil,
                            source: .server,
                            dependentKeys: nil
                        )
                    )
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    private func failingStream<Operation: GraphQLOperation>(
        _ error: any Error
    ) -> AsyncThrowingStream<GraphQLResponse<Operation>, any Error> {
        AsyncThrowingStream { continuation in
            continuation.finish(throwing: error)
        }
    }

    func requestedPasskeyCursors() -> [String?] {
        lock.lock()
        defer { lock.unlock() }
        return passkeyCursors
    }

    private func passkeyResponse(
        id: String,
        hasNextPage: Bool,
        endCursor: String?
    ) -> [String: Any] {
        let passkey: [String: Any] = [
            "__typename": "Passkey",
            "id": id,
            "name": "MacBook",
            "created": "2026-07-12T00:00:00Z",
            "lastUsed": NSNull()
        ]
        let edge: [String: Any] = [
            "__typename": "AccountPasskeysConnectionEdge",
            "cursor": "edge-\(id)",
            "node": passkey
        ]
        let pageInfo: [String: Any] = [
            "__typename": "PageInfo",
            "hasNextPage": hasNextPage,
            "endCursor": endCursor.map { $0 as Any } ?? NSNull()
        ]
        let passkeys: [String: Any] = [
            "__typename": "AccountPasskeysConnection",
            "edges": [edge],
            "pageInfo": pageInfo
        ]
        let viewer: [String: Any] = [
            "__typename": "Account",
            "id": "account-1",
            "passkeys": passkeys
        ]
        return ["viewer": viewer]
    }
}

struct PasskeyTaskLifecycleWiringTests {
    @Test @MainActor
    func cancelledPasskeyLoadKeepsPreviouslyLoadedItemsAndReturnsToIdle() async {
        let credentials = PasskeyLifecycleCredentialStore(values: ["sessionToken": "session-1"])
        let invalidations = PasskeyLifecycleInvalidationStore()
        let transport = PasskeyLifecycleNetworkTransport()
        let client = ApolloClient(
            networkTransport: transport,
            store: ApolloStore(cache: InMemoryNormalizedCache())
        )
        let manager = AuthManager(
            client: client,
            sessionCredentialStore: credentials,
            sessionInvalidationStore: invalidations
        )

        await manager.loadSession()
        #expect(manager.isAuthenticated)

        await manager.loadPasskeys()
        let loadedPasskeys = manager.passkeys
        #expect(loadedPasskeys.map(\.id) == ["passkey-1", "passkey-2"])
        #expect(transport.requestedPasskeyCursors() == [nil, "page-1"])

        await manager.loadPasskeys()

        #expect(manager.passkeys == loadedPasskeys)
        #expect(manager.passkeyListLoadState == .idle)
        #expect(manager.passkeysLoadError == nil)
        #expect(transport.requestedPasskeyCursors() == [nil, "page-1", nil])
    }

    @Test @MainActor
    func replacingAndCancellingOwnedPasskeyTasksPropagatesCancellation() async {
        let probe = PasskeyTaskCancellationProbe()
        let owner = PasskeyTaskOwner()

        owner.start {
            await probe.run(id: "cancelled-before-start")
        }
        owner.cancel()
        await Task.yield()

        owner.start {
            await probe.run(id: "first")
        }
        await probe.waitUntilStarted(id: "first")

        owner.start {
            await probe.run(id: "replacement")
        }
        await probe.waitUntilCancelled(id: "first")
        await probe.waitUntilStarted(id: "replacement")

        owner.cancel()
        await probe.waitUntilCancelled(id: "replacement")

        let startedIDs = await probe.startedIDs()
        let cancelledIDs = await probe.cancelledIDs()
        #expect(startedIDs == ["first", "replacement"])
        #expect(cancelledIDs == ["first", "replacement"])
    }

    @Test
    func cancelledPasskeyWorkIsSilentThroughTheProductionPresentationPolicy() {
        #expect(!PasskeyAuthorizationErrorPolicy.shouldPresent(CancellationError()))
        #expect(!PasskeyAuthorizationErrorPolicy.shouldPresent(PasskeyServiceError.cancelled))
        #expect(PasskeyAuthorizationErrorPolicy.shouldPresent(PasskeyServiceError.authorizationFailed))
        #expect(PasskeyAuthorizationErrorPolicy.shouldPresent(URLError(.notConnectedToInternet)))
    }

    @Test @MainActor
    func cancellingCallerAfterPasskeyAuthorizationStillCompletesLoginAndViewerFetch() async throws {
        let credentials = PasskeyLifecycleCredentialStore(values: [:])
        let authorizer = ControllablePasskeyAuthorizer()
        let transport = PasskeySignInCommitNetworkTransport(
            suspendLoginMutation: true,
            suspendViewerQuery: true
        )
        let manager = makePasskeyCommitManager(
            transport: transport,
            authorizer: authorizer,
            credentials: credentials
        )

        let signInTask = Task { @MainActor in
            try await manager.signInWithPasskey()
        }

        let loginOutcome = await waitForPasskeyFixtureEvent(
            "LoginByPasskeyMutation start",
            orTerminationOf: signInTask
        ) {
            await transport.waitUntilLoginStarted()
            return await transport.loginRequestCount() > 0
        }
        guard loginOutcome == .eventObserved else {
            await abandonPasskeyFixture(transport: transport, signInTask: signInTask)
            return
        }
        signInTask.cancel()
        await Task.yield()

        await transport.releaseLogin()
        let viewerOutcome = await waitForPasskeyFixtureEvent(
            "ViewerQuery start",
            orTerminationOf: signInTask
        ) {
            await transport.waitUntilViewerStarted()
            return await transport.viewerRequestCount() > 0
        }
        guard viewerOutcome == .eventObserved else {
            await abandonPasskeyFixture(transport: transport, signInTask: signInTask)
            return
        }
        await transport.releaseViewer()

        try await signInTask.value

        #expect(manager.isAuthenticated)
        #expect(manager.sessionToken == "session-passkey")
        #expect(manager.currentAccount?.id == "account-1")
        #expect(await credentials.value(for: "sessionToken") == "session-passkey")
        #expect(await !transport.wasLoginCancelled())
        #expect(await !transport.wasViewerCancelled())
    }

    @Test @MainActor
    func cancellingCallerWhenIsAuthenticatedFlipsStillCompletesViewerFetch() async throws {
        let credentials = PasskeyLifecycleCredentialStore(values: [:])
        let invalidations = PasskeyLifecycleInvalidationStore()
        let authorizer = ControllablePasskeyAuthorizer()
        let transport = PasskeySignInCommitNetworkTransport(
            suspendLoginMutation: false,
            suspendViewerQuery: true
        )
        let manager = AuthManager(
            client: ApolloClient(
                networkTransport: transport,
                store: ApolloStore(cache: InMemoryNormalizedCache())
            ),
            sessionCredentialStore: credentials,
            sessionInvalidationStore: invalidations,
            passkeyAuthorizer: authorizer
        )

        let signInTask = Task { @MainActor in
            try await manager.signInWithPasskey()
        }

        let viewerOutcome = await waitForPasskeyFixtureEvent(
            "ViewerQuery start",
            orTerminationOf: signInTask
        ) {
            await transport.waitUntilViewerStarted()
            return await transport.viewerRequestCount() > 0
        }
        guard viewerOutcome == .eventObserved else {
            await abandonPasskeyFixture(transport: transport, signInTask: signInTask)
            return
        }
        #expect(manager.isAuthenticated)
        #expect(manager.sessionToken == "session-passkey")
        #expect(manager.currentAccount == nil)

        signInTask.cancel()
        await Task.yield()
        await transport.releaseViewer()

        try await signInTask.value

        #expect(manager.isAuthenticated)
        #expect(manager.sessionToken == "session-passkey")
        #expect(manager.currentAccount?.id == "account-1")
        #expect(await !transport.wasViewerCancelled())
    }

    @Test @MainActor
    func cancellingCallerBeforePasskeyAuthorizationCompletesSkipsLoginMutation() async {
        let credentials = PasskeyLifecycleCredentialStore(values: [:])
        let invalidations = PasskeyLifecycleInvalidationStore()
        let authorizer = ControllablePasskeyAuthorizer(suspendAuthenticate: true)
        let transport = PasskeySignInCommitNetworkTransport()
        let manager = AuthManager(
            client: ApolloClient(
                networkTransport: transport,
                store: ApolloStore(cache: InMemoryNormalizedCache())
            ),
            sessionCredentialStore: credentials,
            sessionInvalidationStore: invalidations,
            passkeyAuthorizer: authorizer
        )

        let signInTask = Task { @MainActor in
            try await manager.signInWithPasskey()
        }

        guard await waitForPasskeyPrompt(authorizer, orTerminationOf: signInTask) else {
            await abandonPasskeyFixture(transport: transport, signInTask: signInTask)
            return
        }
        signInTask.cancel()

        do {
            try await signInTask.value
            Issue.record("Expected cancelled passkey authorization to throw")
        } catch let error as PasskeyServiceError {
            #expect(error == .cancelled)
        } catch {
            Issue.record("Unexpected error from cancelled passkey authorization: \(error)")
        }

        #expect(await transport.loginRequestCount() == 0)
        #expect(!manager.isAuthenticated)
        #expect(manager.sessionToken == nil)
        #expect(await credentials.value(for: "sessionToken") == nil)
    }

    @Test @MainActor
    func explicitSignOutDuringPasskeyCommitCancelsCommitAndStaysSignedOut() async {
        let credentials = PasskeyLifecycleCredentialStore(values: [:])
        let invalidations = PasskeyLifecycleInvalidationStore()
        let authorizer = ControllablePasskeyAuthorizer()
        let transport = PasskeySignInCommitNetworkTransport(
            suspendLoginMutation: true,
            suspendViewerQuery: false
        )
        let manager = AuthManager(
            client: ApolloClient(
                networkTransport: transport,
                store: ApolloStore(cache: InMemoryNormalizedCache())
            ),
            sessionCredentialStore: credentials,
            sessionInvalidationStore: invalidations,
            passkeyAuthorizer: authorizer
        )

        let signInTask = Task { @MainActor in
            try await manager.signInWithPasskey()
        }

        await transport.waitUntilLoginStarted()
        await manager.signOut()
        await transport.releaseLogin()

        do {
            try await signInTask.value
            Issue.record("Expected explicit sign-out to cancel in-flight passkey commit")
        } catch is CancellationError {
            // Expected when explicit signOut cancels the commit task.
        } catch {
            Issue.record("Unexpected error after explicit signOut during passkey commit: \(error)")
        }

        #expect(!manager.isAuthenticated)
        #expect(manager.sessionToken == nil)
        #expect(manager.currentAccount == nil)
        #expect(await credentials.value(for: "sessionToken") == nil)
        #expect(await transport.viewerRequestCount() == 0)
    }
}

// Commit-ownership and fixture-hygiene tests, kept separate so each suite body stays reviewable.
extension PasskeyTaskLifecycleWiringTests {
    @Test @MainActor
    func explicitSignOutWhilePasskeyPromptIsSuspendedRejectsTheLateCommit() async {
        let credentials = PasskeyLifecycleCredentialStore(values: [:])
        let authorizer = ControllablePasskeyAuthorizer(suspendAuthenticate: true)
        let transport = PasskeySignInCommitNetworkTransport()
        let manager = makePasskeyCommitManager(
            transport: transport,
            authorizer: authorizer,
            credentials: credentials
        )

        let signInTask = Task { @MainActor in
            try await manager.signInWithPasskey()
        }
        guard await waitForPasskeyPrompt(authorizer, orTerminationOf: signInTask) else {
            await abandonPasskeyFixture(transport: transport, signInTask: signInTask)
            return
        }

        await manager.signOut()
        authorizer.completeAuthentication()

        do {
            try await signInTask.value
            Issue.record("Expected sign-out during the passkey prompt to reject the late commit")
        } catch is CancellationError {
            // Explicit sign-out wins over an authorization that resumes afterwards.
        } catch {
            Issue.record("Unexpected error after sign-out during the passkey prompt: \(error)")
        }

        #expect(await transport.loginRequestCount() == 0)
        #expect(await transport.viewerRequestCount() == 0)
        #expect(!manager.isAuthenticated)
        #expect(manager.sessionToken == nil)
        #expect(await credentials.value(for: "sessionToken") == nil)
    }

    @Test @MainActor
    func secondPasskeySignInIsRejectedWithoutCancellingTheInFlightCommit() async throws {
        let credentials = PasskeyLifecycleCredentialStore(values: [:])
        let authorizer = ControllablePasskeyAuthorizer()
        let transport = PasskeySignInCommitNetworkTransport(
            suspendLoginMutation: true,
            suspendViewerQuery: false
        )
        let manager = makePasskeyCommitManager(
            transport: transport,
            authorizer: authorizer,
            credentials: credentials
        )

        // First scene: authorized and suspended inside the login mutation.
        let firstSignIn = Task { @MainActor in
            try await manager.signInWithPasskey()
        }
        let loginOutcome = await waitForPasskeyFixtureEvent(
            "first LoginByPasskeyMutation start",
            orTerminationOf: firstSignIn
        ) {
            await transport.waitUntilLoginStarted()
            return await transport.loginRequestCount() > 0
        }
        guard loginOutcome == .eventObserved else {
            await abandonPasskeyFixture(transport: transport, signInTask: firstSignIn)
            return
        }

        // Second scene: tries to sign in while the first commit is still in flight. It must be
        // refused before prompting instead of reporting the first account's login as its own.
        let secondSignIn = Task { @MainActor in
            try await manager.signInWithPasskey()
        }
        await expectRejectedAsSignInInProgress(secondSignIn)
        #expect(authorizer.authenticateCallCount == 1)
        #expect(await transport.loginRequestCount() == 1)
        #expect(await !transport.wasLoginCancelled())

        await transport.releaseLogin()
        let firstResult = await firstSignIn.result
        _ = await secondSignIn.result

        #expect(throws: Never.self) { try firstResult.get() }
        #expect(await transport.loginRequestCount() == 1)
        #expect(await !transport.wasLoginCancelled())
        #expect(manager.isAuthenticated)
        #expect(manager.sessionToken == "session-passkey")
        #expect(manager.currentAccount?.id == "account-1")
        #expect(await credentials.value(for: "sessionToken") == "session-passkey")
    }

    @Test @MainActor
    func finishedPasskeyAttemptReleasesTheSingleAttemptSlot() async {
        let authorizer = ControllablePasskeyAuthorizer(suspendAuthenticate: true)
        let transport = PasskeySignInCommitNetworkTransport()
        let manager = makePasskeyCommitManager(transport: transport, authorizer: authorizer)

        let firstSignIn = Task { @MainActor in
            try await manager.signInWithPasskey()
        }
        guard await waitForPasskeyPrompt(authorizer, orTerminationOf: firstSignIn) else {
            await abandonPasskeyFixture(transport: transport, signInTask: firstSignIn)
            return
        }
        firstSignIn.cancel()
        _ = await firstSignIn.result

        let secondSignIn = Task { @MainActor in
            try await manager.signInWithPasskey()
        }
        let prompted = await waitUntil(timeout: .seconds(10)) {
            authorizer.authenticateCallCount == 2
        }
        await abandonPasskeyFixture(transport: transport, signInTask: secondSignIn)
        _ = await secondSignIn.result

        #expect(prompted, "A new passkey attempt was refused after the previous attempt ended")
    }

    @Test @MainActor
    func replayingAnEarlierLogoutCleanupDoesNotRejectALaterPasskeyAttempt() async {
        // An earlier sign-out left durable cleanup unfinished: its credential is still stored
        // and its invalidation marker is still pending.
        let credentials = PasskeyLifecycleCredentialStore(values: ["sessionToken": "old-session"])
        let invalidations = PasskeyLifecycleInvalidationStore()
        await invalidations.markPending(SessionInvalidationMarker(token: "old-session"))
        let authorizer = ControllablePasskeyAuthorizer(suspendAuthenticate: true)
        let transport = PasskeySignInCommitNetworkTransport()
        let manager = makePasskeyCommitManager(
            transport: transport,
            authorizer: authorizer,
            credentials: credentials,
            invalidations: invalidations
        )

        let signInTask = Task { @MainActor in
            try await manager.signInWithPasskey()
        }
        guard await waitForPasskeyPrompt(authorizer, orTerminationOf: signInTask) else {
            await abandonPasskeyFixture(transport: transport, signInTask: signInTask)
            return
        }

        // Protected data becomes available during the prompt, so retryPendingSessionLoad
        // replays the old logout's cleanup through loadSession.
        await manager.loadSession()
        #expect(await invalidations.pendingMarker() == nil)
        #expect(await credentials.value(for: "sessionToken") == nil)

        authorizer.completeAuthentication()
        let result = await signInTask.result

        #expect(throws: Never.self) { try result.get() }
        #expect(await transport.loginRequestCount() == 1)
        #expect(manager.isAuthenticated)
        #expect(manager.sessionToken == "session-passkey")
        #expect(await credentials.value(for: "sessionToken") == "session-passkey")
    }

    @Test @MainActor
    func fixtureWaitResolvesWhenSignInEndsBeforeTheAwaitedEvent() async {
        let authorizer = ControllablePasskeyAuthorizer(suspendAuthenticate: true)
        let transport = PasskeySignInCommitNetworkTransport(suspendViewerQuery: true)
        let manager = makePasskeyCommitManager(transport: transport, authorizer: authorizer)
        let signInTask = Task { @MainActor in
            try await manager.signInWithPasskey()
        }
        guard await waitForPasskeyPrompt(authorizer, orTerminationOf: signInTask) else {
            await abandonPasskeyFixture(transport: transport, signInTask: signInTask)
            return
        }
        signInTask.cancel()

        let outcome = await waitForPasskeyFixtureEvent(
            "ViewerQuery start",
            orTerminationOf: signInTask,
            recordsMissingEvent: false
        ) {
            await transport.waitUntilViewerStarted()
            return await transport.viewerRequestCount() > 0
        }
        await abandonPasskeyFixture(transport: transport, signInTask: signInTask)

        #expect(outcome == .signInTaskFinished)
        #expect(await transport.viewerRequestCount() == 0)
    }

    @Test @MainActor
    func fixtureWaitTimesOutWhenNeitherEventNorTerminationArrives() async {
        let authorizer = ControllablePasskeyAuthorizer(suspendAuthenticate: true)
        let transport = PasskeySignInCommitNetworkTransport(suspendViewerQuery: true)
        let manager = makePasskeyCommitManager(transport: transport, authorizer: authorizer)
        let signInTask = Task { @MainActor in
            try await manager.signInWithPasskey()
        }
        guard await waitForPasskeyPrompt(authorizer, orTerminationOf: signInTask) else {
            await abandonPasskeyFixture(transport: transport, signInTask: signInTask)
            return
        }

        let outcome = await waitForPasskeyFixtureEvent(
            "ViewerQuery start",
            orTerminationOf: signInTask,
            timeout: .milliseconds(200),
            recordsMissingEvent: false
        ) {
            await transport.waitUntilViewerStarted()
            return await transport.viewerRequestCount() > 0
        }
        await abandonPasskeyFixture(transport: transport, signInTask: signInTask)
        _ = await signInTask.result

        #expect(outcome == .timedOut)
        #expect(await transport.viewerRequestCount() == 0)
    }
}

private enum PasskeyFixtureWaitOutcome: Equatable, Sendable {
    case eventObserved
    case fixtureReleased
    case signInTaskFinished
    case timedOut
}

@MainActor
private func makePasskeyCommitManager(
    transport: PasskeySignInCommitNetworkTransport,
    authorizer: ControllablePasskeyAuthorizer,
    credentials: PasskeyLifecycleCredentialStore = PasskeyLifecycleCredentialStore(values: [:]),
    invalidations: PasskeyLifecycleInvalidationStore = PasskeyLifecycleInvalidationStore()
) -> AuthManager {
    AuthManager(
        client: ApolloClient(
            networkTransport: transport,
            store: ApolloStore(cache: InMemoryNormalizedCache())
        ),
        sessionCredentialStore: credentials,
        sessionInvalidationStore: invalidations,
        passkeyAuthorizer: authorizer
    )
}

@MainActor
private final class PasskeySignInResultBox {
    var result: Result<Void, any Error>?
}

/// Waits (bounded) for a competing sign-in to end and asserts it was refused, not joined.
@MainActor
private func expectRejectedAsSignInInProgress(
    _ signInTask: Task<Void, any Error>,
    sourceLocation: SourceLocation = #_sourceLocation
) async {
    let outcome = PasskeySignInResultBox()
    Task { @MainActor in
        outcome.result = await signInTask.result
    }
    let ended = await waitUntil(timeout: .seconds(5)) {
        outcome.result != nil
    }
    #expect(
        ended,
        "Second passkey sign-in was not rejected while the first commit was in flight",
        sourceLocation: sourceLocation
    )
    switch outcome.result {
    case let .failure(error as AuthError) where error == .passkeySignInInProgress:
        break
    case let .failure(error):
        Issue.record("Expected passkeySignInInProgress, received \(error)", sourceLocation: sourceLocation)
    case .success:
        Issue.record(
            "Second passkey sign-in reported success without submitting its own credential",
            sourceLocation: sourceLocation
        )
    case nil:
        break
    }
}

/// Bounded wait for the passkey prompt: resolves on the prompt, on sign-in termination, or on
/// timeout, so a sign-in that ends before invoking the authorizer fails instead of hanging.
@MainActor
private func waitForPasskeyPrompt(
    _ authorizer: ControllablePasskeyAuthorizer,
    orTerminationOf signInTask: Task<Void, any Error>,
    timeout: Duration = .seconds(10),
    sourceLocation: SourceLocation = #_sourceLocation
) async -> Bool {
    let outcome = await waitForPasskeyFixtureEvent(
        "passkey prompt start",
        orTerminationOf: signInTask,
        timeout: timeout,
        sourceLocation: sourceLocation
    ) {
        await authorizer.waitUntilAuthenticateStarted()
        return await authorizer.hasStartedAuthenticate
    }
    if outcome != .eventObserved {
        // Let the still-pending observer finish instead of leaking its continuation.
        authorizer.releaseStartWaiters()
    }
    return outcome == .eventObserved
}

private actor PasskeyFixtureWaitLatch {
    private var outcome: PasskeyFixtureWaitOutcome?
    private var waiters: [CheckedContinuation<PasskeyFixtureWaitOutcome, Never>] = []

    func resolve(_ candidate: PasskeyFixtureWaitOutcome) {
        guard outcome == nil else { return }
        outcome = candidate
        let pending = waiters
        waiters.removeAll()
        pending.forEach { $0.resume(returning: candidate) }
    }

    func wait() async -> PasskeyFixtureWaitOutcome {
        if let outcome { return outcome }
        return await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }
}

/// Waits for a fixture event, but also resolves when the sign-in task ends first or the
/// timeout elapses, so a flow that stops early fails the test instead of hanging it.
@MainActor
private func waitForPasskeyFixtureEvent(
    _ eventName: String,
    orTerminationOf signInTask: Task<Void, any Error>,
    timeout: Duration = .seconds(10),
    recordsMissingEvent: Bool = true,
    sourceLocation: SourceLocation = #_sourceLocation,
    observe: @escaping @Sendable () async -> Bool
) async -> PasskeyFixtureWaitOutcome {
    let latch = PasskeyFixtureWaitLatch()
    Task {
        let observed = await observe()
        await latch.resolve(observed ? .eventObserved : .fixtureReleased)
    }
    Task {
        _ = await signInTask.result
        await latch.resolve(.signInTaskFinished)
    }
    let timeoutWatcher = Task {
        try? await Task.sleep(for: timeout)
        await latch.resolve(.timedOut)
    }
    let outcome = await latch.wait()
    timeoutWatcher.cancel()
    if recordsMissingEvent, outcome != .eventObserved {
        let reason = switch outcome {
        case .signInTaskFinished: "the sign-in task finished first"
        case .timedOut: "timed out after \(timeout)"
        case .fixtureReleased: "the fixture was released first"
        case .eventObserved: ""
        }
        Issue.record("Missing fixture event '\(eventName)': \(reason)", sourceLocation: sourceLocation)
    }
    return outcome
}

/// Releases every suspended fixture continuation and cancels the caller so nothing outlives the test.
@MainActor
private func abandonPasskeyFixture(
    transport: PasskeySignInCommitNetworkTransport,
    signInTask: Task<Void, any Error>
) async {
    signInTask.cancel()
    await transport.releaseAllFixtureContinuations()
}

@MainActor
private func waitUntil(timeout: Duration, _ condition: @MainActor () -> Bool) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: timeout)
    while !condition() {
        guard clock.now < deadline else { return false }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}

@MainActor
private final class ControllablePasskeyAuthorizer: PasskeyAuthorizing {
    let authenticationResponse = HackersPub.JSON(
        encodableDictionary: ["kind": "authentication"]
    )
    private let suspendAuthenticate: Bool
    private var authenticateDidStart = false
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var authenticateContinuation: CheckedContinuation<HackersPub.JSON, any Error>?
    private(set) var authenticateCallCount = 0

    init(suspendAuthenticate: Bool = false) {
        self.suspendAuthenticate = suspendAuthenticate
    }

    var hasStartedAuthenticate: Bool {
        authenticateDidStart
    }

    func authenticate(options _: PasskeyAuthenticationOptions) async throws -> HackersPub.JSON {
        authenticateCallCount += 1
        guard suspendAuthenticate else {
            return authenticationResponse
        }

        return try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                guard !Task.isCancelled else {
                    continuation.resume(throwing: PasskeyServiceError.cancelled)
                    return
                }
                authenticateDidStart = true
                authenticateContinuation = continuation
                let waiters = startWaiters
                startWaiters.removeAll()
                waiters.forEach { $0.resume() }
            }
        }, onCancel: {
            Task { @MainActor [weak self] in
                guard let self, let continuation = self.authenticateContinuation else { return }
                self.authenticateContinuation = nil
                continuation.resume(throwing: PasskeyServiceError.cancelled)
            }
        })
    }

    func register(options _: PasskeyRegistrationOptions) async throws -> HackersPub.JSON {
        throw PasskeyServiceError.unsupportedCredential
    }

    func completeAuthentication() {
        guard let continuation = authenticateContinuation else { return }
        authenticateContinuation = nil
        continuation.resume(returning: authenticationResponse)
    }

    func waitUntilAuthenticateStarted() async {
        guard !authenticateDidStart else { return }
        await withCheckedContinuation { continuation in
            startWaiters.append(continuation)
        }
    }

    func releaseStartWaiters() {
        let waiters = startWaiters
        startWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }
}

private actor PasskeySignInCommitCoordinator {
    private let suspendLoginMutation: Bool
    private let suspendViewerQuery: Bool
    private var loginRequests = 0
    private var viewerRequests = 0
    private var loginStarted = false
    private var viewerStarted = false
    private var loginReleased = false
    private var viewerReleased = false
    private var loginCancelled = false
    private var viewerCancelled = false
    private var loginStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var viewerStartWaiters: [CheckedContinuation<Void, Never>] = []
    private var loginReleaseWaiters: [CheckedContinuation<Void, Never>] = []
    private var viewerReleaseWaiters: [CheckedContinuation<Void, Never>] = []

    init(suspendLoginMutation: Bool, suspendViewerQuery: Bool) {
        self.suspendLoginMutation = suspendLoginMutation
        self.suspendViewerQuery = suspendViewerQuery
    }

    func beginLogin(isCallerCancelled: Bool) async {
        loginRequests += 1
        if isCallerCancelled {
            loginCancelled = true
        }
        loginStarted = true
        let waiters = loginStartWaiters
        loginStartWaiters.removeAll()
        waiters.forEach { $0.resume() }

        guard suspendLoginMutation, !loginReleased else { return }
        await withCheckedContinuation { continuation in
            loginReleaseWaiters.append(continuation)
        }
    }

    func beginViewer(isCallerCancelled: Bool) async {
        viewerRequests += 1
        if isCallerCancelled {
            viewerCancelled = true
        }
        viewerStarted = true
        let waiters = viewerStartWaiters
        viewerStartWaiters.removeAll()
        waiters.forEach { $0.resume() }

        guard suspendViewerQuery, !viewerReleased else { return }
        await withCheckedContinuation { continuation in
            viewerReleaseWaiters.append(continuation)
        }
    }

    func markLoginCancelled() {
        loginCancelled = true
        releaseLogin()
    }

    func markViewerCancelled() {
        viewerCancelled = true
        releaseViewer()
    }

    func waitUntilLoginStarted() async {
        guard !loginStarted else { return }
        await withCheckedContinuation { continuation in
            loginStartWaiters.append(continuation)
        }
    }

    func waitUntilViewerStarted() async {
        guard !viewerStarted else { return }
        await withCheckedContinuation { continuation in
            viewerStartWaiters.append(continuation)
        }
    }

    func releaseLogin() {
        loginReleased = true
        let waiters = loginReleaseWaiters
        loginReleaseWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }

    func releaseViewer() {
        viewerReleased = true
        let waiters = viewerReleaseWaiters
        viewerReleaseWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }

    /// Resumes every suspended fixture continuation, including start waiters for events that never happened.
    func releaseAll() {
        releaseLogin()
        releaseViewer()
        let startWaiters = loginStartWaiters + viewerStartWaiters
        loginStartWaiters.removeAll()
        viewerStartWaiters.removeAll()
        startWaiters.forEach { $0.resume() }
    }

    func wasLoginCancelled() -> Bool {
        loginCancelled
    }

    func wasViewerCancelled() -> Bool {
        viewerCancelled
    }

    func loginRequestCount() -> Int {
        loginRequests
    }

    func viewerRequestCount() -> Int {
        viewerRequests
    }
}

private final class PasskeySignInCommitNetworkTransport: NetworkTransport, @unchecked Sendable {
    private let coordinator: PasskeySignInCommitCoordinator

    init(suspendLoginMutation: Bool = false, suspendViewerQuery: Bool = false) {
        coordinator = PasskeySignInCommitCoordinator(
            suspendLoginMutation: suspendLoginMutation,
            suspendViewerQuery: suspendViewerQuery
        )
    }

    func send<Query: GraphQLQuery>(
        query _: Query,
        fetchBehavior _: FetchBehavior,
        requestConfiguration _: RequestConfiguration
    ) throws -> AsyncThrowingStream<GraphQLResponse<Query>, any Error> {
        guard Query.operationName == HackersPub.ViewerQuery.operationName else {
            return failingStream(URLError(.unsupportedURL))
        }

        let callerCancelled = Task.isCancelled
        let coordinator = coordinator
        return AsyncThrowingStream { continuation in
            let work = Task {
                await coordinator.beginViewer(isCallerCancelled: callerCancelled)
                if Task.isCancelled {
                    continuation.finish(throwing: CancellationError())
                    return
                }
                do {
                    let responseData = try await Query.Data(data: Self.viewerResponse())
                    continuation.yield(
                        GraphQLResponse(
                            data: responseData,
                            extensions: nil,
                            errors: nil,
                            source: .server,
                            dependentKeys: nil
                        )
                    )
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { termination in
                if case .cancelled = termination {
                    work.cancel()
                    Task { await coordinator.markViewerCancelled() }
                }
            }
        }
    }

    func send<Mutation: GraphQLMutation>(
        mutation: Mutation,
        requestConfiguration _: RequestConfiguration
    ) throws -> AsyncThrowingStream<GraphQLResponse<Mutation>, any Error> {
        if mutation is HackersPub.GetPasskeyAuthenticationOptionsMutation {
            return immediateResponseStream(data: Self.authenticationOptionsResponse())
        }

        if mutation is HackersPub.LoginByPasskeyMutation {
            let callerCancelled = Task.isCancelled
            let coordinator = coordinator
            return AsyncThrowingStream { continuation in
                let work = Task {
                    await coordinator.beginLogin(isCallerCancelled: callerCancelled)
                    if Task.isCancelled {
                        continuation.finish(throwing: CancellationError())
                        return
                    }
                    do {
                        let responseData = try await Mutation.Data(data: Self.loginResponse())
                        continuation.yield(
                            GraphQLResponse(
                                data: responseData,
                                extensions: nil,
                                errors: nil,
                                source: .server,
                                dependentKeys: nil
                            )
                        )
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }
                continuation.onTermination = { termination in
                    if case .cancelled = termination {
                        work.cancel()
                        Task { await coordinator.markLoginCancelled() }
                    }
                }
            }
        }

        return failingStream(URLError(.notConnectedToInternet))
    }

    func waitUntilLoginStarted() async {
        await coordinator.waitUntilLoginStarted()
    }

    func waitUntilViewerStarted() async {
        await coordinator.waitUntilViewerStarted()
    }

    func releaseLogin() async {
        await coordinator.releaseLogin()
    }

    func releaseViewer() async {
        await coordinator.releaseViewer()
    }

    func releaseAllFixtureContinuations() async {
        await coordinator.releaseAll()
    }

    func wasLoginCancelled() async -> Bool {
        await coordinator.wasLoginCancelled()
    }

    func wasViewerCancelled() async -> Bool {
        await coordinator.wasViewerCancelled()
    }

    func loginRequestCount() async -> Int {
        await coordinator.loginRequestCount()
    }

    func viewerRequestCount() async -> Int {
        await coordinator.viewerRequestCount()
    }

    private func immediateResponseStream<Operation: GraphQLOperation>(
        data: [String: Any]
    ) -> AsyncThrowingStream<GraphQLResponse<Operation>, any Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    let responseData = try await Operation.Data(data: data)
                    continuation.yield(
                        GraphQLResponse(
                            data: responseData,
                            extensions: nil,
                            errors: nil,
                            source: .server,
                            dependentKeys: nil
                        )
                    )
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    private func failingStream<Operation: GraphQLOperation>(
        _ error: any Error
    ) -> AsyncThrowingStream<GraphQLResponse<Operation>, any Error> {
        AsyncThrowingStream { continuation in
            continuation.finish(throwing: error)
        }
    }

    private static func authenticationOptionsResponse() -> [String: Any] {
        [
            "getPasskeyAuthenticationOptions": [
                "challenge": "Y2hhbGxlbmdl",
                "rpId": "hackers.pub"
            ]
        ]
    }

    private static func loginResponse() -> [String: Any] {
        [
            "loginByPasskey": [
                "__typename": "Session",
                "id": "session-passkey",
                "account": [
                    "__typename": "Account",
                    "id": "account-1",
                    "username": "alice",
                    "name": "Alice",
                    "avatarUrl": "https://hackers.pub/avatar.png",
                    "handle": "@alice@hackers.pub"
                ]
            ]
        ]
    }

    private static func viewerResponse() -> [String: Any] {
        [
            "viewer": [
                "__typename": "Account",
                "id": "account-1",
                "uuid": "8a68d305-54a1-4d17-b7cd-73428d8fa947",
                "emails": NSNull(),
                "username": "alice",
                "name": "Alice",
                "bio": "",
                "avatarMediumId": NSNull(),
                "avatarUrl": "https://hackers.pub/avatar.png",
                "handle": "@alice@hackers.pub",
                "links": []
            ]
        ]
    }
}

private actor PasskeyTaskCancellationProbe {
    private var started: [String] = []
    private var cancelled: [String] = []

    func run(id: String) async {
        started.append(id)
        do {
            try await Task.sleep(nanoseconds: UInt64.max)
        } catch is CancellationError {
            cancelled.append(id)
        } catch {
            Issue.record("Unexpected task-owner probe error: \(error)")
        }
    }

    func waitUntilStarted(id: String) async {
        let deadline = Date().addingTimeInterval(2)
        while !started.contains(id), Date() < deadline {
            await Task.yield()
        }
        if !started.contains(id) {
            Issue.record("Timed out waiting for passkey task \(id) to start")
        }
    }

    func waitUntilCancelled(id: String) async {
        let deadline = Date().addingTimeInterval(2)
        while !cancelled.contains(id), Date() < deadline {
            await Task.yield()
        }
        if !cancelled.contains(id) {
            Issue.record("Timed out waiting for passkey task \(id) to cancel")
        }
    }

    func startedIDs() -> [String] {
        started
    }

    func cancelledIDs() -> [String] {
        cancelled
    }
}
