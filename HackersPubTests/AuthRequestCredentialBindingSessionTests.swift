import Foundation
@testable import HackersPub
import Testing

@MainActor
struct AuthRequestCredentialBindingSessionTests {
    @Test(arguments: [
        ("alice", "alice", true),
        ("alice", "bob", false),
        ("alice", nil, false),
        (nil, "bob", false),
        (nil, nil, false)
    ] as [(String?, String?, Bool)])
    func onlyTheSessionThatStartedARequestMaySendIt(started: String?, live: String?, isAllowed: Bool) {
        let binding = AuthRequestCredentialBinding(sessionToken: started)

        #expect(((try? binding.validate(live)) != nil) == isAllowed)
    }
}
