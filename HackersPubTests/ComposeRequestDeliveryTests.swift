import Foundation
@testable import HackersPub
import Testing

struct ComposeRequestDeliveryTests {
    @Test(arguments: [
        URLError.Code.notConnectedToInternet, .cannotFindHost, .cannotConnectToHost, .dataNotAllowed
    ])
    func requestsThatNeverLeftAreSafeToRepeat(code: URLError.Code) {
        #expect(!RequestDelivery.mayHaveSucceeded(after: URLError(code)))
    }

    @Test(arguments: [URLError.Code.timedOut, .networkConnectionLost, .badServerResponse, .cancelled])
    func lostAnswersAreNotSafeToRepeat(code: URLError.Code) {
        #expect(RequestDelivery.mayHaveSucceeded(after: URLError(code)))
    }

    @Test func refusalsAreFinalAndUnreadableAnswersAreNot() {
        #expect(!RequestDelivery.mayHaveSucceeded(after: ServiceResponseError.notAuthenticated))
        #expect(!RequestDelivery.mayHaveSucceeded(after: ServiceResponseError.notAllowed))
        #expect(!RequestDelivery.mayHaveSucceeded(after: ServiceResponseError.invalidInput(field: "content")))
        #expect(RequestDelivery.mayHaveSucceeded(after: ServiceResponseError.unexpectedResponse))
        #expect(RequestDelivery.mayHaveSucceeded(after: CancellationError()))
    }

    @Test func uploadErrorsHaveUsefulCategories() {
        func category(_ error: MediumUploadError) -> UserFacingError.Category {
            UserFacingErrorMapper.map(error, context: .compose).category
        }
        #expect(category(.fileTooLarge) == .tooLarge)
        #expect(category(.invalidImage) == .unsupported)
        #expect(category(.notAuthenticated) == .signedOut)
        #expect(category(.uploadTargetFailed(503)) == .serverBusy(retryAfter: nil))
        #expect(category(.uploadTargetFailed(403)) == .unknown)
        #expect(category(.server("raw text")) == .unknown)
    }
}
