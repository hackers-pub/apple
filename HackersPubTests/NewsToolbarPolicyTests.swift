@testable import HackersPub
import Testing

struct NewsToolbarPolicyTests {
    @Test func onlyASignedInModeratorSeesTheAdminControl() {
        #expect(NewsToolbarPolicy.showsAdmin(isAuthenticated: true, isModerator: true))
        #expect(!NewsToolbarPolicy.showsAdmin(isAuthenticated: true, isModerator: false))
        #expect(!NewsToolbarPolicy.showsAdmin(isAuthenticated: false, isModerator: true))
    }
}
