@testable import HackersPub
import Security
import Testing

struct KeychainPersistencePolicyTests {
    @Test func addsOnlyWhenAnUpdateFindsNoExistingItem() {
        #expect(KeychainPersistencePolicy.saveAction(forUpdateStatus: errSecSuccess) == .complete)
        #expect(KeychainPersistencePolicy.saveAction(forUpdateStatus: errSecItemNotFound) == .add)
        #expect(KeychainPersistencePolicy.saveAction(forUpdateStatus: errSecInteractionNotAllowed) == .fail)
    }

    @Test func retriesSessionLoadingWhenProtectedDataIsUnavailable() {
        #expect(KeychainPersistencePolicy.shouldRetrySessionLoad(for: errSecInteractionNotAllowed))
        #expect(!KeychainPersistencePolicy.shouldRetrySessionLoad(for: errSecItemNotFound))
    }
}
