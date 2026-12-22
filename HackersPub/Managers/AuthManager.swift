// The session lifecycle is intentionally co-located so ownership checks remain auditable.
// swiftlint:disable file_length
@preconcurrency import Apollo
import ApolloAPI
import Foundation
import Network
import UIKit

enum AuthSessionInvalidationPolicy {
    static func shouldClearLocalSession(
        hasResponseData: Bool,
        viewerIsNil: Bool,
        graphQLErrorsPresent: Bool,
        httpStatusCode: Int?
    ) -> Bool {
        if let httpStatusCode {
            // The server never answers 403 for an expired session, but a firewall may.
            return httpStatusCode == 401
        }

        return hasResponseData && viewerIsNil && !graphQLErrorsPresent
    }
}

struct PasskeyInfo: Identifiable, Hashable {
    let id: String
    let name: String
    let created: String
    let lastUsed: String?
}

struct PasskeyPage: Equatable {
    let passkeys: [PasskeyInfo]
    let hasNextPage: Bool
    let endCursor: String?
}

typealias PasskeyPageLoader = @MainActor (String?) async throws -> PasskeyPage

enum PasskeyPaginationResult: Equatable {
    case loaded([PasskeyInfo])
    case discardedForSessionChange
}

enum PasskeyPaginationError: LocalizedError, Equatable {
    case missingConnection
    case missingEndCursor
    case nonProgressingCursor
    case requestFailed(String)

    var errorDescription: String? {
        switch self {
        case .missingConnection, .missingEndCursor, .nonProgressingCursor:
            return NSLocalizedString("passkey.error.failed", comment: "Passkey operation failed error")
        case let .requestFailed(message):
            return message
        }
    }
}

@MainActor
func loadAllPasskeys(
    expectedSessionToken: String,
    currentSessionToken: () -> String?,
    fetchPage: (String?) async throws -> PasskeyPage
) async throws -> PasskeyPaginationResult {
    var allPasskeys: [PasskeyInfo] = []
    var seenPasskeyIDs: Set<String> = []
    var visitedCursors: Set<String> = []
    var cursor: String?

    while true {
        try Task.checkCancellation()
        guard currentSessionToken() == expectedSessionToken else {
            return .discardedForSessionChange
        }
        let page = try await fetchPage(cursor)
        try Task.checkCancellation()
        guard currentSessionToken() == expectedSessionToken else {
            return .discardedForSessionChange
        }
        for passkey in page.passkeys where seenPasskeyIDs.insert(passkey.id).inserted {
            allPasskeys.append(passkey)
        }
        guard page.hasNextPage else { return .loaded(allPasskeys) }
        guard let endCursor = page.endCursor,
              !endCursor.isEmpty,
              endCursor != cursor,
              visitedCursors.insert(endCursor).inserted
        else {
            throw page.endCursor == nil
                ? PasskeyPaginationError.missingEndCursor
                : PasskeyPaginationError.nonProgressingCursor
        }
        cursor = endCursor
    }
}

struct PasskeyListRequestContext {
    let id: UUID
    let sessionToken: String?
}

private enum PasskeySignInCommitContext {
    @TaskLocal static var activeID: UUID?
}

@Observable
@MainActor
// Splitting this lifecycle across files would obscure ordering-sensitive ownership guards.
// swiftlint:disable:next type_body_length
class AuthManager {
    static let shared = AuthManager()
    static let passkeyPageSize: Int32 = 50
    private static let requestTimeout: TimeInterval = 15

    let client: ApolloClient
    let passkeyAuthorizer: any PasskeyAuthorizing
    private let sessionCredentialStore: any SessionCredentialStore
    private let sessionInvalidationStore: any SessionInvalidationStore
    /// Receives the account's UUID, and nothing else about the person.
    private let setMonitoringUserID: (String?) -> Void
    /// Forgets what the previous account shared, saved and followed.
    private let resetViewerState: @MainActor () -> Void
    private let purgeSteps: [SessionPurgeStep]
    private let identityStore: AccountIdentityStore?
    let challengeStore: SignInChallengeStore?
    /// Set on a fresh install until the Keychain holds nothing from an earlier one.
    private var pendingCredentialReset: InstallationRecord?
    private let credentialOperationLane = SessionCredentialOperationLane()
    /// Push target cleanup around sign-out; `nil` in tests that do not exercise push.
    private let pushLifecycle: (any PushSessionLifecycleHandling)?
    /// Upper bound on the pre-revoke push unregistration so sign-out never blocks on it.
    private let pushUnregisterTimeout: Duration

    private(set) var sessionToken: String?
    private(set) var currentAccount: HackersPub.ViewerQuery.Data.Viewer?
    private var storedIdentity: CachedAccountIdentity?
    private struct EndingSession {
        let identity: AuthSessionIdentity
        /// `nil` while another session is replacing it.
        let reason: SessionEndReason?
    }

    /// The session that is being ended or replaced. Nobody counts as its account any more.
    private var endingSession: EndingSession?
    /// Who is signed in. At launch this is known before currentAccount, which needs the network. It is
    /// nil from the moment sign-out or an account switch starts.
    var accountIdentity: CachedAccountIdentity? {
        endingSession?.identity == sessionIdentity ? nil : sessionAccount
    }

    private var sessionAccount: CachedAccountIdentity? {
        currentAccount.map(CachedAccountIdentity.init) ?? storedIdentity
    }

    private(set) var passkeys: [PasskeyInfo] = []
    private(set) var passkeysLoadError: String?
    private(set) var passkeyListLoadState: PasskeyListLoadState = .idle
    var isLoadingPasskeys: Bool {
        passkeyListLoadState == .loading
    }

    private var activePasskeyListRequestID: UUID?
    private var activePasskeySignInCommitTask: Task<Void, any Error>?
    private var activePasskeySignInCommitID: UUID?
    /// The single admitted passkey sign-in attempt, held from before the prompt until it ends.
    private var activePasskeySignInAttemptID: UUID?
    var passkeyPageLoader: PasskeyPageLoader?
    private(set) var sessionGeneration: UInt64 = 0
    private(set) var isAuthenticated = false
    /// Until the stored session has been read. It does not wait for the network.
    private(set) var isLoading = true
    /// The session a viewer request is running for.
    private var viewerRequestSession: AuthSessionIdentity?
    private var needsViewerRetry = false
    private var needsProtectedDataRetry = false

    private convenience init() {
        // This must come before anything that creates files, such as the Apollo cache.
        let credentialReset = Self.launchCredentialReset()
        self.init(
            client: apolloClient,
            sessionCredentialStore: Self.launchCredentialStore,
            sessionInvalidationStore: Self.launchInvalidationStore,
            setMonitoringUserID: { DiagnosticsReporter.shared.setUser(id: $0) },
            pushLifecycle: PushNotificationCoordinator.shared,
            resetViewerState: Self.resetSharedViewerState,
            purgeSteps: SessionPurgeStep.all,
            identityStore: Self.launchIdentityStore,
            challengeStore: SignInChallengeStore(),
            pendingCredentialReset: credentialReset
        )
        observeProtectedDataAvailability()
        Task {
            await observeConnectivity(NWPathMonitor().map { $0.status == .satisfied })
        }
        Task {
            await loadSession()
        }
    }

    static func resetSharedViewerState() {
        PostInteractionStore.shared.reset()
        ActorRelationshipCoordinator.shared.reset()
    }

    private static func launchCredentialReset() -> InstallationRecord? {
        #if DEBUG
            // Such a launch does not use the Keychain.
            guard E2ELaunchConfiguration.current == nil else { return nil }
        #endif
        let record = InstallationRecord.app
        return record.needsCredentialReset() ? record : nil
    }

    private static var launchIdentityStore: AccountIdentityStore {
        #if DEBUG
            if E2ELaunchConfiguration.current != nil {
                return AccountIdentityStore(key: "auth.accountIdentity.e2e")
            }
        #endif
        return AccountIdentityStore()
    }

    private static var launchCredentialStore: any SessionCredentialStore {
        #if DEBUG
            if let store = E2ESessionStore.launched { return store }
        #endif
        return KeychainHelper.shared
    }

    private static var launchInvalidationStore: any SessionInvalidationStore {
        #if DEBUG
            if let store = E2ESessionStore.launched { return store }
        #endif
        return UserDefaultsSessionInvalidationStore.shared
    }

    init(
        client: ApolloClient,
        sessionCredentialStore: any SessionCredentialStore,
        sessionInvalidationStore: any SessionInvalidationStore,
        passkeyAuthorizer: any PasskeyAuthorizing = PasskeyService.shared,
        setMonitoringUserID: @escaping (String?) -> Void = { _ in },
        pushLifecycle: (any PushSessionLifecycleHandling)? = nil,
        pushUnregisterTimeout: Duration = .seconds(3),
        resetViewerState: @escaping @MainActor () -> Void = {},
        purgeSteps: [SessionPurgeStep] = [],
        identityStore: AccountIdentityStore? = nil,
        challengeStore: SignInChallengeStore? = nil,
        pendingCredentialReset: InstallationRecord? = nil
    ) {
        self.client = client
        self.passkeyAuthorizer = passkeyAuthorizer
        self.sessionCredentialStore = sessionCredentialStore
        self.sessionInvalidationStore = sessionInvalidationStore
        self.setMonitoringUserID = setMonitoringUserID
        self.pushLifecycle = pushLifecycle
        self.pushUnregisterTimeout = pushUnregisterTimeout
        self.resetViewerState = resetViewerState
        self.purgeSteps = purgeSteps
        self.identityStore = identityStore
        self.challengeStore = challengeStore
        self.pendingCredentialReset = pendingCredentialReset
    }

    init(
        authenticatedSessionToken: String,
        initialPasskeys: [PasskeyInfo] = [],
        passkeyPageLoader: @escaping PasskeyPageLoader
    ) {
        client = apolloClient
        passkeyAuthorizer = PasskeyService.shared
        sessionCredentialStore = KeychainHelper.shared
        sessionInvalidationStore = UserDefaultsSessionInvalidationStore.shared
        setMonitoringUserID = { _ in }
        resetViewerState = {}
        purgeSteps = []
        identityStore = nil
        challengeStore = nil
        pushLifecycle = nil
        pushUnregisterTimeout = .seconds(3)
        sessionToken = authenticatedSessionToken
        passkeys = initialPasskeys
        self.passkeyPageLoader = passkeyPageLoader
        isAuthenticated = true
        isLoading = false
    }

    // This state machine preserves the ordering of credential and invalidation cleanup.
    // swiftlint:disable:next cyclomatic_complexity function_body_length
    func loadSession() async {
        let identityAtStart = sessionIdentity
        isLoading = true
        defer { isLoading = false }

        #if DEBUG
            if UITestLaunchConfiguration.forcesGuestSession {
                applyLoggedOutState()
                return
            }
        #endif

        let pendingMarker = await sessionInvalidationStore.pendingMarker()
        guard ownsSessionIdentity(identityAtStart) else { return }

        // Try to load token from keychain
        do {
            if let installation = pendingCredentialReset {
                try await sessionCredentialStore.delete(key: "sessionToken")
                guard ownsSessionIdentity(identityAtStart) else { return }
                finishCredentialReset(installation)
            }
            let token = try await sessionCredentialStore.get(key: "sessionToken")
            guard ownsSessionIdentity(identityAtStart) else { return }

            if var pendingMarker {
                if pendingMarker.isLegacy {
                    let upgradedMarker = SessionInvalidationMarker(token: token)
                    await sessionInvalidationStore.markPending(upgradedMarker)
                    guard ownsSessionIdentity(identityAtStart) else {
                        await sessionInvalidationStore.clearPending(upgradedMarker)
                        return
                    }
                    pendingMarker = upgradedMarker
                }

                if pendingMarker.matches(token: token) {
                    let loggedOut = await finishPendingSessionInvalidation(
                        marker: pendingMarker,
                        expectedIdentity: AuthSessionIdentity(
                            token: token,
                            generation: identityAtStart.generation
                        ),
                        isCleanupReplay: true
                    )
                    if loggedOut {
                        await notifyPushSessionEnded()
                    }
                    return
                }

                if token == nil {
                    do {
                        try await client.clearCache()
                    } catch {
                        guard ownsSessionIdentity(identityAtStart) else { return }
                        #if DEBUG
                            let message = String(describing: error)
                            NSLog("Error clearing Apollo cache during pending invalidation: \(message)")
                        #endif
                        return
                    }
                    guard ownsSessionIdentity(identityAtStart) else { return }
                    await purge(tokenFingerprint: pendingMarker.tokenFingerprint, reason: pendingMarker.reason)
                    guard ownsSessionIdentity(identityAtStart) else { return }
                }

                await sessionInvalidationStore.clearPending(pendingMarker)
                guard ownsSessionIdentity(identityAtStart) else { return }
                if token == nil {
                    // Replayed cleanup of a sign-out whose credential is already gone.
                    await notifyPushSessionEnded()
                    guard ownsSessionIdentity(identityAtStart) else { return }
                }
            }

            needsProtectedDataRetry = false

            if let token {
                installSessionToken(token)
                // Show the app now. Without a network the session stays, and the viewer is asked again later.
                isLoading = false
                await fetchViewer()
            }
        } catch let error as KeychainError where error.isProtectedDataUnavailable {
            guard ownsSessionIdentity(identityAtStart) else { return }
            needsProtectedDataRetry = true
            #if DEBUG
                NSLog("Session keychain data is unavailable until protected data becomes active")
            #endif
        } catch {
            guard ownsSessionIdentity(identityAtStart) else { return }
            needsProtectedDataRetry = false
            #if DEBUG
                NSLog("Error loading session: \(String(describing: error))")
            #endif
        }
    }

    func fetchViewer() async {
        await fetchViewer(expectedIdentity: sessionIdentity)
    }

    private func fetchViewer(expectedIdentity: AuthSessionIdentity) async {
        guard ownsSessionIdentity(expectedIdentity) else { return }
        guard sessionToken != nil else {
            isAuthenticated = false
            currentAccount = nil
            return
        }

        viewerRequestSession = expectedIdentity
        await requestViewer(expectedIdentity: expectedIdentity)
        guard viewerRequestSession == expectedIdentity else { return }
        viewerRequestSession = nil
        if needsViewerRetry {
            needsViewerRetry = false
            await retryViewerIfNeeded()
        }
    }

    /// Asks again who is signed in after the first attempt failed.
    func retryViewerIfNeeded() async {
        guard sessionToken != nil, currentAccount == nil else { return }
        guard viewerRequestSession != sessionIdentity else {
            // The running request may have started without a network, so repeat it if it fails.
            needsViewerRetry = true
            return
        }
        await fetchViewer()
    }

    /// A response looked as if the session had been ended elsewhere. Asks for the viewer, and only that
    /// answer ends the session here.
    func sessionWasRejected(token: String) {
        let identity = sessionIdentity
        guard token == identity.token, viewerRequestSession != identity, endingSession?.identity != identity else {
            return
        }
        // Claimed here, so that several rejected requests lead to one question.
        viewerRequestSession = identity
        Task { await fetchViewer(expectedIdentity: identity) }
    }

    /// Returns when the statuses end.
    func observeConnectivity(_ isConnected: some AsyncSequence<Bool, Never>) async {
        var wasConnected = true
        for await isConnected in isConnected {
            if isConnected, !wasConnected {
                await retryViewerIfNeeded()
            }
            wasConnected = isConnected
        }
    }

    private func requestViewer(expectedIdentity: AuthSessionIdentity) async {
        do {
            var requestConfiguration = client.defaultRequestConfiguration
            requestConfiguration.requestTimeout = Self.requestTimeout
            // The account details stay out of the cache on disk.
            requestConfiguration.writeResultsToCache = false
            let binding = AuthRequestCredentialBinding(sessionToken: expectedIdentity.token)
            let response = try await AuthRequestCredentialBinding.$current.withValue(binding) {
                try await client.fetch(
                    query: HackersPub.ViewerQuery(),
                    cachePolicy: .networkOnly,
                    requestConfiguration: requestConfiguration
                )
            }
            guard ownsSessionIdentity(expectedIdentity) else { return }
            let graphQLErrorsPresent = !(response.errors?.isEmpty ?? true)
            let viewer = response.data?.viewer

            if AuthSessionInvalidationPolicy.shouldClearLocalSession(
                hasResponseData: response.data != nil,
                viewerIsNil: viewer == nil,
                graphQLErrorsPresent: graphQLErrorsPresent,
                httpStatusCode: nil
            ) {
                await invalidateLocalSession(expectedIdentity: expectedIdentity)
                return
            }

            if let viewer {
                currentAccount = viewer
                isAuthenticated = true
                if let token = expectedIdentity.token {
                    identityStore?.save(CachedAccountIdentity(viewer), token: token)
                }
                setMonitoringUserID(viewer.uuid)
            } else {
                // Partial/malformed GraphQL data is not proof that the credential expired.
                isAuthenticated = sessionToken != nil
            }
        } catch {
            guard ownsSessionIdentity(expectedIdentity) else { return }
            let httpStatusCode = (error as? ResponseCodeInterceptor.ResponseCodeError)?.response.statusCode
            if AuthSessionInvalidationPolicy.shouldClearLocalSession(
                hasResponseData: false,
                viewerIsNil: false,
                graphQLErrorsPresent: false,
                httpStatusCode: httpStatusCode
            ) {
                await invalidateLocalSession(expectedIdentity: expectedIdentity)
                return
            }

            #if DEBUG
                NSLog("Viewer fetch failed without an authentication status: \(String(describing: error))")
            #endif
            // Preserve a known local session for a later retry or offline cache access.
            isAuthenticated = sessionToken != nil
        }
    }

    /// Ends the session on this device first, so that neither a slow network nor quitting the app can
    /// leave the person signed in, and then tells the server.
    func signOut() async {
        cancelActivePasskeySignInCommit()
        let identityAtStart = reserveSessionReplacement()
        guard let token = identityAtStart.token else {
            await invalidateLocalSession(expectedIdentity: identityAtStart, reason: .signedOut)
            return
        }

        let removePushTarget = pushLifecycle?.prepareTargetRemoval(sessionToken: token)
        await invalidateLocalSession(expectedIdentity: identityAtStart, reason: .signedOut)

        await AuthRequestCredentialBinding.$endedSessionToken.withValue(token) {
            // The push target belongs to the session on the server. Remove it separately, so that a
            // failed revocation does not leave the device subscribed.
            if let removePushTarget {
                await self.run(removePushTarget)
            }
            do {
                var requestConfiguration = client.defaultRequestConfiguration
                requestConfiguration.requestTimeout = Self.requestTimeout
                _ = try await client.perform(
                    mutation: HackersPub.RevokeSessionMutation(sessionId: token),
                    requestConfiguration: requestConfiguration
                )
            } catch {
                #if DEBUG
                    NSLog("Error revoking session: \(String(describing: error))")
                #endif
            }
        }
    }

    /// Ends the session of an account that no longer exists on the server. Does nothing if another
    /// session was installed meanwhile.
    func finishAccountDeletion(sessionToken deletedSessionToken: String?) async {
        guard let deletedSessionToken, sessionToken == deletedSessionToken else { return }
        cancelActivePasskeySignInCommit()
        await invalidateLocalSession(expectedIdentity: reserveSessionReplacement(), reason: .accountDeleted)
    }

    func invalidateLocalSession() async {
        await invalidateLocalSession(expectedIdentity: sessionIdentity)
    }

    func invalidateLocalSession(
        expectedIdentity: AuthSessionIdentity,
        reason: SessionEndReason = .expired
    ) async {
        guard ownsSessionIdentity(expectedIdentity) else { return }
        var reason = reason
        if let endingSession, endingSession.identity == expectedIdentity,
           let earlierReason = endingSession.reason, earlierReason.isChosen {
            // The server may reject the session while the person is signing out.
            reason = earlierReason
        }
        endingSession = EndingSession(identity: expectedIdentity, reason: reason)
        cancelActivePasskeySignInCommit()
        let marker = SessionInvalidationMarker(token: expectedIdentity.token, reason: reason)
        await sessionInvalidationStore.markPending(marker)
        guard ownsSessionIdentity(expectedIdentity) else {
            await sessionInvalidationStore.clearPending(marker)
            return
        }

        let loggedOut = await finishPendingSessionInvalidation(
            marker: marker,
            expectedIdentity: expectedIdentity
        )
        if loggedOut {
            await notifyPushSessionEnded()
        }
    }

    private func run(_ removePushTarget: @escaping PushTargetRemoval) async {
        let timeout = pushUnregisterTimeout
        let work = Task { @MainActor in
            await removePushTarget(timeout)
        }
        // The removal enforces its own timeout. This bound holds even if it does not.
        if await !BoundedTaskWait().wait(for: work, timeout: timeout) {
            work.cancel()
        }
    }

    /// Idempotent push cleanup after the local session ended. Skipped when a replacement session
    /// was installed meanwhile.
    private func notifyPushSessionEnded() async {
        guard let pushLifecycle, sessionToken == nil else { return }
        await pushLifecycle.sessionEnded()
    }

    /// - Parameter invalidatesInFlightAttempts: Advances the session generation so in-flight work
    ///   bound to the previous identity (for example a passkey sign-in) is rejected.
    private func applyLoggedOutState(invalidatesInFlightAttempts: Bool = true) {
        needsProtectedDataRetry = false
        if invalidatesInFlightAttempts {
            sessionGeneration &+= 1
        }
        sessionToken = nil
        currentAccount = nil
        storedIdentity = nil
        setMonitoringUserID(nil)
        passkeys = []
        passkeysLoadError = nil
        activePasskeyListRequestID = nil
        passkeyListLoadState.finishLoading()
        isAuthenticated = false
        resetViewerState()
    }

    private func finishPendingSessionInvalidation(
        marker: SessionInvalidationMarker,
        expectedIdentity: AuthSessionIdentity,
        isCleanupReplay: Bool = false
    ) async -> Bool {
        guard ownsSessionGeneration(expectedIdentity) else { return false }
        let activeMarker = await sessionInvalidationStore.pendingMarker()
        guard ownsSessionGeneration(expectedIdentity), activeMarker == marker else { return false }

        // Replaying the durable cleanup of a logout that already happened changes no in-memory
        // session, so it must not reject attempts that started after that logout. Only an explicit
        // logout or invalidation of a live session invalidates in-flight attempts.
        let endedAccount = sessionAccount
        applyLoggedOutState(invalidatesInFlightAttempts: !isCleanupReplay || sessionToken != nil)
        let cleanupIdentity = sessionIdentity
        await purge(tokenFingerprint: marker.tokenFingerprint, account: endedAccount, reason: marker.reason)
        // Credential deletion and cache invalidation are independent cleanup steps: a failed
        // keychain delete must not leave the previous account's normalized cache behind.
        var credentialError: (any Error)?
        if let token = expectedIdentity.token {
            do {
                try await discardPersistedSession(matching: token)
            } catch {
                credentialError = error
            }
        }
        // A replacement session that took over meanwhile clears the cache itself before
        // consuming the still-pending marker.
        guard ownsSessionIdentity(cleanupIdentity) else { return false }
        var cacheError: (any Error)?
        do {
            try await client.clearCache()
        } catch {
            cacheError = error
        }
        guard ownsSessionIdentity(cleanupIdentity) else { return false }

        guard credentialError == nil, cacheError == nil else {
            // Keep the marker so relaunch or a replacement session finishes the cleanup.
            noteUnfinishedSessionCleanup(credentialError: credentialError, cacheError: cacheError)
            return true
        }

        await sessionInvalidationStore.clearPending(marker)
        guard ownsSessionIdentity(cleanupIdentity) else { return false }
        needsProtectedDataRetry = false
        return true
    }

    /// - Parameter reason: `nil` when another session replaces this one or the reason is unknown.
    private func purge(
        tokenFingerprint: String?,
        account: CachedAccountIdentity? = nil,
        reason: SessionEndReason?
    ) async {
        let account = account ?? identityStore?.identity(tokenFingerprint: tokenFingerprint)
        for step in purgeSteps where !step.requiresChosenEnd || reason?.isChosen == true {
            await step.run(account)
        }
        // Last, because a repeated cleanup needs to know the account.
        identityStore?.remove(tokenFingerprint: tokenFingerprint)
    }

    private func finishCredentialReset(_ installation: InstallationRecord) {
        installation.finishCredentialReset()
        pendingCredentialReset = nil
    }

    private func noteUnfinishedSessionCleanup(credentialError: (any Error)?, cacheError: (any Error)?) {
        let keychainError = credentialError as? KeychainError
        needsProtectedDataRetry = keychainError?.isProtectedDataUnavailable == true
        #if DEBUG
            let failures = [credentialError, cacheError].compactMap { $0.map { String(describing: $0) } }
            NSLog("Session invalidation cleanup is unfinished: \(failures.joined(separator: "; "))")
        #endif
    }

    func persistAndInstallSession(_ id: String) async throws {
        let replacementIdentity = reserveSessionReplacement()
        let previousToken = replacementIdentity.token
        if previousToken != nil, previousToken != id {
            endingSession = EndingSession(identity: replacementIdentity, reason: nil)
        }
        defer {
            // If the switch failed, the previous account is still signed in.
            if endingSession?.identity == replacementIdentity { endingSession = nil }
        }
        // A pending marker means the previous account's cleanup is unfinished. Clear its cache
        // before the new credential becomes durable: relaunch treats a non-matching credential
        // as newer and keeps the cache.
        let markerBeforePersist = await sessionInvalidationStore.pendingMarker()
        guard ownsSessionIdentity(replacementIdentity) else { return }
        if markerBeforePersist != nil || (previousToken != nil && previousToken != id) {
            try await client.clearCache()
            guard ownsSessionIdentity(replacementIdentity) else { return }
            // An unfinished sign-out is finished here, but only for the account that signed out.
            let marksThisAccount = previousToken == nil || markerBeforePersist?.matches(token: previousToken) == true
            await purge(
                tokenFingerprint: markerBeforePersist?.tokenFingerprint
                    ?? SessionInvalidationMarker.fingerprint(for: previousToken),
                account: previousToken == nil ? nil : sessionAccount,
                reason: marksThisAccount ? markerBeforePersist?.reason : nil
            )
            guard ownsSessionIdentity(replacementIdentity) else { return }
        }
        guard try await persistSession(id, expectedIdentity: replacementIdentity) else { return }
        if let pendingCredentialReset {
            // The new credential replaced whatever an earlier install had left.
            finishCredentialReset(pendingCredentialReset)
        }
        let markerToClear = await sessionInvalidationStore.pendingMarker()
        guard ownsSessionIdentity(replacementIdentity) else {
            try await discardPersistedSession(matching: id)
            return
        }
        if let markerToClear {
            if markerToClear != markerBeforePersist {
                // The marker appeared after the pre-persist check; its cache must be cleared
                // before the replacement may consume it.
                do {
                    try await client.clearCache()
                } catch {
                    try await discardPersistedSession(matching: id)
                    throw error
                }
                guard ownsSessionIdentity(replacementIdentity) else {
                    try await discardPersistedSession(matching: id)
                    return
                }
            }
            await sessionInvalidationStore.clearPending(markerToClear)
        }
        guard ownsSessionIdentity(replacementIdentity) else {
            try await discardPersistedSession(matching: id)
            return
        }
        installSessionToken(id)
        await fetchViewer()
    }

    private func persistSession(
        _ token: String,
        expectedIdentity: AuthSessionIdentity
    ) async throws -> Bool {
        await credentialOperationLane.enter()
        do {
            try await sessionCredentialStore.save(key: "sessionToken", value: token)
            guard ownsSessionIdentity(expectedIdentity) else {
                _ = try await sessionCredentialStore.delete(
                    key: "sessionToken",
                    matchingValue: token
                )
                await credentialOperationLane.leave()
                return false
            }
            await credentialOperationLane.leave()
            return true
        } catch {
            await credentialOperationLane.leave()
            throw error
        }
    }

    private func discardPersistedSession(matching token: String) async throws {
        await credentialOperationLane.enter()
        do {
            _ = try await sessionCredentialStore.delete(
                key: "sessionToken",
                matchingValue: token
            )
            await credentialOperationLane.leave()
        } catch {
            await credentialOperationLane.leave()
            throw error
        }
    }

    var sessionIdentity: AuthSessionIdentity {
        AuthSessionIdentity(token: sessionToken, generation: sessionGeneration)
    }

    func ownsSessionIdentity(_ identity: AuthSessionIdentity) -> Bool {
        sessionIdentity == identity
    }

    func performPasskeySignInCommit(
        expectedIdentity: AuthSessionIdentity,
        _ operation: @escaping @MainActor (AuthSessionIdentity) async throws -> Void
    ) async throws {
        // Explicit sign-out or invalidation after the attempt began wins over its late commit.
        guard ownsSessionIdentity(expectedIdentity) else { throw CancellationError() }
        // An authorized commit is never cancelled by another caller (for example a second scene's
        // SignInView). A competing commit is refused: joining would report the first account's
        // login as success for a credential that was never submitted.
        guard activePasskeySignInCommitTask == nil else {
            throw AuthError.passkeySignInInProgress
        }

        let commitID = UUID()
        activePasskeySignInCommitID = commitID
        let task = Task { @MainActor in
            defer {
                if self.activePasskeySignInCommitID == commitID {
                    self.activePasskeySignInCommitID = nil
                    self.activePasskeySignInCommitTask = nil
                }
            }
            try Task.checkCancellation()
            guard self.ownsSessionIdentity(expectedIdentity) else {
                throw CancellationError()
            }
            try await PasskeySignInCommitContext.$activeID.withValue(commitID) {
                try await operation(expectedIdentity)
            }
        }
        activePasskeySignInCommitTask = task
        try await task.value
    }

    private func cancelActivePasskeySignInCommit() {
        guard let activeID = activePasskeySignInCommitID,
              PasskeySignInCommitContext.activeID != activeID
        else {
            return
        }
        activePasskeySignInCommitTask?.cancel()
        activePasskeySignInCommitTask = nil
        activePasskeySignInCommitID = nil
    }

    /// Admits one passkey sign-in attempt per manager, before any prompt is shown.
    func beginPasskeySignInAttempt() throws -> UUID {
        guard activePasskeySignInAttemptID == nil else {
            throw AuthError.passkeySignInInProgress
        }
        let attemptID = UUID()
        activePasskeySignInAttemptID = attemptID
        return attemptID
    }

    func endPasskeySignInAttempt(_ attemptID: UUID) {
        guard activePasskeySignInAttemptID == attemptID else { return }
        activePasskeySignInAttemptID = nil
    }

    private func ownsSessionGeneration(_ identity: AuthSessionIdentity) -> Bool {
        sessionGeneration == identity.generation
    }

    private func installSessionToken(_ token: String) {
        needsProtectedDataRetry = false
        sessionGeneration &+= 1
        let isNewSession = sessionToken != token
        sessionToken = token
        if isNewSession {
            setMonitoringUserID(nil)
            currentAccount = nil
            storedIdentity = identityStore?.identity(
                tokenFingerprint: SessionInvalidationMarker.fingerprint(for: token)
            )
            // Also covers what a guest or a late response of the previous session left behind.
            resetViewerState()
        }
        // A persisted credential is usable offline while viewer verification is pending.
        isAuthenticated = true
    }

    private func reserveSessionReplacement() -> AuthSessionIdentity {
        precondition(sessionGeneration < UInt64.max, "Session generation exhausted")
        sessionGeneration += 1
        return sessionIdentity
    }

    func removePasskeyFromList(id: String) {
        passkeys.removeAll { $0.id == id }
    }

    func beginPasskeyListRequest() -> PasskeyListRequestContext? {
        guard isAuthenticated else {
            activePasskeyListRequestID = nil
            passkeys = []
            passkeysLoadError = nil
            passkeyListLoadState.finishLoading()
            return nil
        }
        passkeysLoadError = nil
        passkeyListLoadState.beginLoading()
        let context = PasskeyListRequestContext(id: UUID(), sessionToken: sessionToken)
        activePasskeyListRequestID = context.id
        return context
    }

    func completePasskeyListRequest(
        _ loadedPasskeys: [PasskeyInfo],
        context: PasskeyListRequestContext
    ) {
        guard ownsPasskeyListRequest(context), !Task.isCancelled else {
            finishPasskeyListRequest(context: context)
            return
        }
        passkeys = loadedPasskeys
        finishPasskeyListRequest(context: context)
    }

    func failPasskeyListRequest(error: any Error, context: PasskeyListRequestContext) {
        guard activePasskeyListRequestID == context.id else { return }
        guard !Task.isCancelled,
              isAuthenticated,
              sessionToken == context.sessionToken
        else {
            finishPasskeyListRequest(context: context)
            return
        }
        activePasskeyListRequestID = nil
        passkeyListLoadState.fail()
        passkeysLoadError = NSLocalizedString(
            "settings.passkeys.loadFailed",
            comment: "Passkey list load failure"
        )
        #if DEBUG
            NSLog("Error loading passkeys: \(String(describing: error))")
        #endif
    }

    func finishPasskeyListRequest(context: PasskeyListRequestContext) {
        guard activePasskeyListRequestID == context.id else { return }
        activePasskeyListRequestID = nil
        passkeyListLoadState.finishLoading()
    }

    private func ownsPasskeyListRequest(_ context: PasskeyListRequestContext) -> Bool {
        activePasskeyListRequestID == context.id &&
            isAuthenticated &&
            sessionToken == context.sessionToken
    }
}

/// Waits for `work` up to `timeout`. Returns `false` on timeout without waiting for `work`.
@MainActor
private final class BoundedTaskWait {
    private var continuation: CheckedContinuation<Bool, Never>?
    private var timer: Task<Void, Never>?

    func wait(for work: Task<Void, Never>, timeout: Duration) async -> Bool {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            timer = Task { @MainActor in
                try? await Task.sleep(for: timeout)
                self.finish(false)
            }
            Task { @MainActor in
                await work.value
                self.finish(true)
            }
        }
    }

    private func finish(_ completed: Bool) {
        guard let continuation else { return }
        self.continuation = nil
        timer?.cancel()
        timer = nil
        continuation.resume(returning: completed)
    }
}

extension AuthManager {
    private func observeProtectedDataAvailability() {
        let notificationCenter = NotificationCenter.default
        let retry: @Sendable (Notification) -> Void = { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.retryPendingSessionLoad()
            }
        }
        notificationCenter.addObserver(
            forName: UIApplication.protectedDataDidBecomeAvailableNotification,
            object: nil,
            queue: .main,
            using: retry
        )
        notificationCenter.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main,
            using: retry
        )
    }

    /// Call when the app becomes active or protected data becomes available.
    func retryPendingSessionLoad() async {
        guard !isLoading else {
            return
        }

        if await sessionInvalidationStore.pendingMarker() != nil {
            guard UIApplication.shared.isProtectedDataAvailable else { return }
            await loadSession()
            return
        }

        guard needsProtectedDataRetry else {
            await retryViewerIfNeeded()
            return
        }
        guard UIApplication.shared.isProtectedDataAvailable else { return }
        await loadSession()
    }
}

// swiftlint:enable file_length
