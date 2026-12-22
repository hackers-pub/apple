import Foundation
@testable import HackersPub
import Testing

struct NewsAdminLoadStateTests {
    @Test func initialFailureRecordsAttemptWithoutMarkingAdminStateLoaded() {
        var state = NewsAdminLoadState()
        let requestID = state.begin()

        state.finish(requestID: requestID, outcome: .failure("offline"))

        #expect(state.hasAttemptedInitialLoad)
        #expect(!state.hasLoadedInitial)
        #expect(!state.isLoading)
        #expect(state.showsInitialFailure)
        #expect(state.initialErrorMessage == "offline")
    }

    @Test func actionFailureAfterInitialSuccessPreservesLoadedAdminState() {
        var state = NewsAdminLoadState()
        let initialRequestID = state.begin()
        state.finish(requestID: initialRequestID, outcome: .success)

        state.recordActionFailure("could not recompute")

        #expect(state.hasAttemptedInitialLoad)
        #expect(state.hasLoadedInitial)
        #expect(!state.showsInitialFailure)
        #expect(state.actionErrorMessage == "could not recompute")
    }
}

struct NewsModerationPresentationStateTests {
    @Test func authorizationFailureRemovesModeratorAffordances() {
        var state = NewsModerationPresentationState(isModerator: true)

        state.record(.notAuthorized)

        #expect(state.error == .notAuthorized)
        #expect(!state.isModerator)
        #expect(state.error?.canRetry == false)
    }

    @Test func authenticationFailureAlsoRemovesModeratorAffordances() {
        var state = NewsModerationPresentationState(isModerator: true)

        state.record(.notAuthenticated)

        #expect(state.error == .notAuthenticated)
        #expect(!state.isModerator)
        #expect(state.error?.canRetry == false)
    }

    @Test func transientResponseFailureKeepsModeratorAffordancesAndCanRetry() {
        var state = NewsModerationPresentationState(isModerator: true)
        let failure = NewsModerationFailure.request(UserFacingError(category: .timedOut, context: .news))

        state.record(failure)

        #expect(state.error == failure)
        #expect(state.isModerator)
        #expect(state.error?.canRetry == true)
    }

    @Test func missingMutationResultStaysRetryableWithoutChangingModeratorStatus() {
        var state = NewsModerationPresentationState(isModerator: true)

        state.record(.missingResult)

        #expect(state.error == .missingResult)
        #expect(state.isModerator)
        #expect(state.error?.canRetry == true)
    }
}

struct NewsExternalURLPolicyTests {
    @Test func allowsHTTPAndHTTPSAndRejectsUnsafeSchemes() {
        #expect(NewsExternalURLPolicy.allowedURL(from: "https://hackers.pub/news")?.absoluteString == "https://hackers.pub/news")
        #expect(NewsExternalURLPolicy.allowedURL(from: "http://example.com/article")?.absoluteString == "http://example.com/article")
        #expect(NewsExternalURLPolicy.allowedURL(from: "javascript:alert(1)") == nil)
        #expect(NewsExternalURLPolicy.allowedURL(from: "file:///etc/passwd") == nil)
        #expect(NewsExternalURLPolicy.allowedURL(from: "tel:+1234567890") == nil)
        #expect(NewsExternalURLPolicy.allowedURL(from: "https:///missing-host") == nil)
    }
}
