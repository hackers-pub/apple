import Foundation
@testable import HackersPub
import Testing

#if DEBUG
    @MainActor
    struct TimelineLaunchNetworkPolicyTests {
        @Test func noLiveRootNetworkUsesTheNamespacedUITestLaunchArgument() {
            #expect(UITestLaunchConfiguration.disablesRootTimelineNetwork(
                arguments: ["-com.hackerspub.ui-test.no-live-root-network"]
            ))
            #expect(!UITestLaunchConfiguration.disablesRootTimelineNetwork(arguments: []))
        }
    }
#endif
