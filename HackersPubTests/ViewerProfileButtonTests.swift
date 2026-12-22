import Foundation
@testable import HackersPub
import Testing

struct ViewerProfileButtonTests {
    @Test func presentationHidesOnlyForGuestsAndKeepsAuthenticatedToolbarSpaceStable() {
        #expect(
            ViewerProfileButtonPresentation.resolve(
                isAuthenticated: false,
                handle: "@viewer@example.com",
                avatarURL: "https://example.com/avatar.png"
            ) == .hidden
        )
        #expect(
            ViewerProfileButtonPresentation.resolve(
                isAuthenticated: true,
                handle: nil,
                avatarURL: nil
            ) == .placeholder
        )
        #expect(
            ViewerProfileButtonPresentation.resolve(
                isAuthenticated: true,
                handle: "@viewer@example.com",
                avatarURL: nil
            ) == .profile(handle: "@viewer@example.com", avatarURL: nil)
        )
    }
}
