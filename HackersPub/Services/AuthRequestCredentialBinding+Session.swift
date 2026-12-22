import Foundation

extension AuthRequestCredentialBinding {
    /// Allows requests only while `sessionToken` is still the live one, and never for a guest.
    init(sessionToken: String?) {
        self.init { liveToken in
            guard let sessionToken, liveToken == sessionToken else {
                throw ServiceResponseError.notAuthenticated
            }
        }
    }

    /// Ties requests to the account that is signed in right now. Capture this when the person acts, before
    /// any suspension: if another account is signed in by the time a request leaves, the request fails.
    @MainActor
    static func currentSession(of authManager: AuthManager = .shared) -> AuthRequestCredentialBinding {
        AuthRequestCredentialBinding(sessionToken: authManager.sessionToken)
    }
}
