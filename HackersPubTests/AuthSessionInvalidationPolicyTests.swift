@testable import HackersPub
import Testing

struct AuthSessionInvalidationPolicyTests {
    @Test func clearsLocalSessionForCompleteUnauthenticatedViewerResponse() {
        #expect(
            AuthSessionInvalidationPolicy.shouldClearLocalSession(
                hasResponseData: true,
                viewerIsNil: true,
                graphQLErrorsPresent: false,
                httpStatusCode: nil
            )
        )
    }

    @Test func onlyClearsLocalSessionForTypedUnauthorizedHTTPStatuses() {
        #expect(
            AuthSessionInvalidationPolicy.shouldClearLocalSession(
                hasResponseData: false,
                viewerIsNil: false,
                graphQLErrorsPresent: false,
                httpStatusCode: 401
            )
        )
        #expect(
            AuthSessionInvalidationPolicy.shouldClearLocalSession(
                hasResponseData: false,
                viewerIsNil: false,
                graphQLErrorsPresent: false,
                httpStatusCode: 403
            )
        )
        #expect(!AuthSessionInvalidationPolicy.shouldClearLocalSession(
            hasResponseData: false,
            viewerIsNil: false,
            graphQLErrorsPresent: false,
            httpStatusCode: 500
        ))
        #expect(!AuthSessionInvalidationPolicy.shouldClearLocalSession(
            hasResponseData: true,
            viewerIsNil: true,
            graphQLErrorsPresent: true,
            httpStatusCode: nil
        ))
    }
}
