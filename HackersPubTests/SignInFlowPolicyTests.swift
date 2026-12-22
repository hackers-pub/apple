@testable import HackersPub
import Testing

struct SignInFlowPolicyTests {
    @Test func trimsUsernamesAndRejectsWhitespaceOnlyInput() {
        #expect(SignInFlowPolicy.trimmedUsername("  alice  ") == "alice")
        #expect(SignInFlowPolicy.canRequestSignInLink(username: "\n \t") == false)
    }

    @Test func acceptsCodesInAnyCaseAndWithSpacesAround() {
        #expect(SignInFlowPolicy.normalizedCode(" ab12cd\n") == "AB12CD")
    }

    @Test func recoversWhenVerificationHasNoSessionToken() {
        #expect(SignInFlowPolicy.verificationAction(loginToken: nil) == .restart)
        #expect(SignInFlowPolicy.verificationAction(loginToken: "") == .restart)
        #expect(SignInFlowPolicy.verificationAction(loginToken: "token") == .verify("token"))
    }
}
