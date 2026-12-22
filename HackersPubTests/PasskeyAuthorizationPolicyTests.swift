import AuthenticationServices
@testable import HackersPub
import Testing

struct PasskeyAuthorizationPolicyTests {
    @Test func mapsCancellationToASilentDomainResult() {
        let cancelled = PasskeyAuthorizationErrorPolicy.serviceError(for: .canceled)

        #expect(cancelled == .cancelled)
        #expect(!PasskeyAuthorizationErrorPolicy.shouldPresent(cancelled))
        #expect(PasskeyAuthorizationErrorPolicy.shouldPresent(.authorizationFailed))
    }
}
