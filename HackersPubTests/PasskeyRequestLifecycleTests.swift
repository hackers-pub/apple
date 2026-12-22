@testable import HackersPub
import Testing

struct PasskeyRequestLifecycleTests {
    @Test func rejectsMissingAnchorsAndConcurrentRequests() throws {
        var slot = PasskeyRequestSlot()

        #expect(throws: PasskeyServiceError.presentationAnchorUnavailable) {
            try slot.reserve(presentationAnchorAvailable: false)
        }

        try slot.reserve(presentationAnchorAvailable: true)
        #expect(throws: PasskeyServiceError.requestInProgress) {
            try slot.reserve(presentationAnchorAvailable: true)
        }
    }

    @Test func releasesTheRequestSlotAndCompletionOnlyOnce() throws {
        var slot = PasskeyRequestSlot()
        var completionGate = PasskeyRequestCompletionGate()

        try slot.reserve(presentationAnchorAvailable: true)
        let completedFirstTime = completionGate.finish()
        let completedSecondTime = completionGate.finish()
        #expect(completedFirstTime)
        #expect(!completedSecondTime)

        slot.release()
        try slot.reserve(presentationAnchorAvailable: true)
    }
}
