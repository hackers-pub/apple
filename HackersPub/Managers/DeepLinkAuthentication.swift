struct AuthSessionIdentity: Equatable, Sendable {
    let token: String?
    let generation: UInt64

    func permitsChallengeMutation(
        current: AuthSessionIdentity,
        isAuthenticated: Bool
    ) -> Bool {
        token == nil && !isAuthenticated && self == current
    }
}

@MainActor
protocol DeepLinkAuthenticating: AnyObject {
    var isAuthenticated: Bool { get }
    var isLoading: Bool { get }
    var sessionIdentity: AuthSessionIdentity { get }

    /// Whether this device asked for the sign-in link with this token.
    func isRequestedChallenge(token: String) -> Bool

    func completeLoginChallenge(
        token: String,
        code: String,
        expectedSession: AuthSessionIdentity
    ) async throws
}

extension DeepLinkAuthenticating {
    var isLoading: Bool {
        false
    }

    func isRequestedChallenge(token _: String) -> Bool {
        false
    }
}
