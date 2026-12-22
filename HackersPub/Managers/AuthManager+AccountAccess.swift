@preconcurrency import Apollo
import Foundation

extension AuthManager {
    func loginByUsername(username: String, verifyUrl: String, locale: String? = nil) async throws -> String {
        let effectiveLocale = AuthLocalePolicy.effectiveLocale(requested: locale)
        let response = try await client.perform(
            mutation: HackersPub.LoginByUsernameMutation(
                username: username,
                locale: effectiveLocale,
                verifyUrl: verifyUrl
            )
        )

        guard let loginResult = response.data?.loginByUsername else {
            throw AuthError.loginFailed
        }

        if let challenge = loginResult.asLoginChallenge {
            challengeStore?.remember(token: challenge.token)
            return challenge.token
        } else if loginResult.asAccountNotFoundError != nil {
            throw AuthError.accountNotFound
        } else if let error = loginResult.asLoginRateLimitedError {
            throw AuthError.rateLimited(retryAfter: error.retryAfter)
        } else if loginResult.asEmailLoginUnavailableError != nil {
            throw AuthError.emailLoginUnavailable
        } else if loginResult.asLoginEmailDeliveryFailedError != nil {
            throw AuthError.emailDeliveryFailed
        } else {
            throw AuthError.loginFailed
        }
    }

    func loginChallengeSessionID(
        from result: HackersPub.CompleteLoginChallengeMutation.Data.CompleteLoginChallenge?
    ) throws -> String {
        guard let result else {
            #if DEBUG
                NSLog("CompleteLoginChallenge returned no result data")
            #endif
            throw AuthError.verificationFailed
        }
        if result.asAccountBannedError != nil {
            throw AuthError.accountBanned
        }
        guard let session = result.asSession else {
            #if DEBUG
                NSLog("CompleteLoginChallenge returned an unsupported result type")
            #endif
            throw AuthError.verificationFailed
        }
        return session.id
    }

    func signInWithPasskey() async throws {
        // A second scene's attempt is refused before prompting rather than joining this one.
        let attemptID = try beginPasskeySignInAttempt()
        defer { endPasskeySignInAttempt(attemptID) }
        // Captured before any network or UI await so an explicit sign-out during the prompt
        // rejects this attempt's commit.
        let attemptIdentity = sessionIdentity
        let sessionId = UUID().uuidString
        let optionsResponse = try await client.perform(
            mutation: HackersPub.GetPasskeyAuthenticationOptionsMutation(sessionId: sessionId)
        )
        guard let optionsJSON = optionsResponse.data?.getPasskeyAuthenticationOptions else {
            throw AuthError.passkeyFailed
        }

        let options = try PasskeyAuthenticationOptions(json: optionsJSON)
        let authenticationResponse = try await passkeyAuthorizer.authenticate(options: options)
        try await performPasskeySignInCommit(expectedIdentity: attemptIdentity) { expectedIdentity in
            let loginResponse = try await self.client.perform(
                mutation: HackersPub.LoginByPasskeyMutation(
                    sessionId: sessionId,
                    authenticationResponse: authenticationResponse
                )
            )
            try Task.checkCancellation()
            guard self.ownsSessionIdentity(expectedIdentity) else {
                throw CancellationError()
            }
            guard let session = loginResponse.data?.loginByPasskey?.asSession else {
                throw AuthError.passkeyFailed
            }
            try await self.persistAndInstallSession(session.id)
        }
    }

    func registerPasskey(name: String) async throws {
        try await boundToCurrentSession { try await self.performPasskeyRegistration(name: name) }
    }

    /// Requests made inside fail if another account signs in before they leave.
    private func boundToCurrentSession<Result>(
        _ operation: @MainActor () async throws -> Result
    ) async rethrows -> Result {
        try await AuthRequestCredentialBinding.$current.withValue(.currentSession(of: self), operation: operation)
    }

    private func performPasskeyRegistration(name: String) async throws {
        if accountIdentity == nil {
            await fetchViewer()
        }
        guard let accountId = accountIdentity?.id else {
            throw AuthError.passkeyFailed
        }

        let optionsResponse = try await client.perform(
            mutation: HackersPub.GetPasskeyRegistrationOptionsMutation(accountId: accountId)
        )
        guard let optionsJSON = optionsResponse.data?.getPasskeyRegistrationOptions else {
            throw AuthError.passkeyFailed
        }

        let options = try PasskeyRegistrationOptions(json: optionsJSON)
        let registrationResponse = try await passkeyAuthorizer.register(options: options)
        let response = try await client.perform(
            mutation: HackersPub.VerifyPasskeyRegistrationMutation(
                accountId: accountId,
                name: name,
                registrationResponse: registrationResponse
            )
        )

        guard response.data?.verifyPasskeyRegistration.verified == true else {
            throw AuthError.passkeyFailed
        }

        await loadPasskeys()
    }

    func revokePasskey(id: String) async throws {
        let response = try await boundToCurrentSession {
            try await client.perform(mutation: HackersPub.RevokePasskeyMutation(passkeyId: id))
        }
        guard response.data?.revokePasskey == id else {
            throw AuthError.passkeyFailed
        }
        removePasskeyFromList(id: id)
    }

    func loadPasskeys() async {
        guard let context = beginPasskeyListRequest() else { return }
        guard let sessionAtLoadStart = context.sessionToken else {
            finishPasskeyListRequest(context: context)
            return
        }

        do {
            let result = try await loadAllPasskeys(
                expectedSessionToken: sessionAtLoadStart,
                currentSessionToken: { self.isAuthenticated ? self.sessionToken : nil },
                fetchPage: { cursor in
                    if let passkeyPageLoader = self.passkeyPageLoader {
                        return try await passkeyPageLoader(cursor)
                    }
                    let binding = AuthRequestCredentialBinding(sessionToken: sessionAtLoadStart)
                    return try await AuthRequestCredentialBinding.$current.withValue(binding) {
                        try await self.fetchPasskeyPage(after: cursor)
                    }
                }
            )
            if case let .loaded(loadedPasskeys) = result {
                completePasskeyListRequest(loadedPasskeys, context: context)
            } else {
                finishPasskeyListRequest(context: context)
            }
        } catch is CancellationError {
            finishPasskeyListRequest(context: context)
        } catch {
            failPasskeyListRequest(error: error, context: context)
        }
    }

    private func fetchPasskeyPage(after cursor: String?) async throws -> PasskeyPage {
        let response = try await client.fetch(
            query: HackersPub.ViewerPasskeysQuery(
                after: cursor.map(GraphQLNullable.some) ?? .none,
                first: Self.passkeyPageSize
            ),
            cachePolicy: .networkOnly
        )
        if let error = response.errors?.first {
            throw PasskeyPaginationError.requestFailed(
                error.message ?? NSLocalizedString("passkey.error.failed", comment: "Passkey operation failed error")
            )
        }
        guard let connection = response.data?.viewer?.passkeys else {
            throw PasskeyPaginationError.missingConnection
        }
        return PasskeyPage(
            passkeys: connection.edges.map {
                PasskeyInfo(id: $0.node.id, name: $0.node.name, created: $0.node.created, lastUsed: $0.node.lastUsed)
            },
            hasNextPage: connection.pageInfo.hasNextPage,
            endCursor: connection.pageInfo.endCursor
        )
    }
}

enum AuthError: LocalizedError, Equatable {
    case loginFailed
    case accountNotFound
    case verificationFailed
    case accountBanned
    case passkeyFailed
    case passkeySignInInProgress
    case sessionChanged
    /// retryAfter is in seconds.
    case rateLimited(retryAfter: Int)
    case emailLoginUnavailable
    case emailDeliveryFailed

    var localizationKey: String {
        switch self {
        case .loginFailed:
            "signIn.error.loginFailed"
        case .accountNotFound:
            "signIn.error.accountNotFound"
        case .verificationFailed:
            "signIn.error.verificationFailed"
        case .accountBanned:
            "signIn.error.accountBanned"
        case .passkeyFailed:
            "passkey.error.failed"
        case .passkeySignInInProgress:
            "passkey.error.requestInProgress"
        case .sessionChanged:
            "signIn.verificationSessionChanged.message"
        case .rateLimited:
            "signIn.error.rateLimited"
        case .emailLoginUnavailable:
            "signIn.error.emailLoginUnavailable"
        case .emailDeliveryFailed:
            "signIn.error.emailDeliveryFailed"
        }
    }

    var errorDescription: String? {
        let message = NSLocalizedString(localizationKey, comment: "Authentication error")
        guard case let .rateLimited(retryAfter) = self else { return message }
        let wait = Duration.seconds(max(1, retryAfter)).formatted(
            .units(
                allowed: [.hours, .minutes, .seconds],
                width: .wide,
                maximumUnitCount: 1,
                fractionalPart: .hide(rounded: .up)
            )
        )
        return String(format: message, wait)
    }
}
