@testable import HackersPub
import Testing

struct PostEngagementAccessPolicyTests {
    @Test(arguments: PostEngagementTrigger.allCases, [false, true])
    func guestsOnlySeeLists(trigger: PostEngagementTrigger, actionsSwapped: Bool) {
        #expect(
            PostEngagementAccessPolicy.share(
                trigger,
                isAuthenticated: false,
                actionsSwapped: actionsSwapped,
                confirmsFirst: false
            ) == .viewShares
        )
        #expect(
            PostEngagementAccessPolicy.quote(trigger, isAuthenticated: false, actionsSwapped: actionsSwapped)
                == .viewQuotes
        )
    }

    @Test(arguments: [
        (PostEngagementTrigger.tap, false, PostShareAction.toggle, PostQuoteAction.compose),
        (.longPress, false, .viewShares, .viewQuotes),
        (.tap, true, .viewShares, .viewQuotes),
        (.longPress, true, .toggle, .compose)
    ])
    func membersChooseWhichGestureActs(
        trigger: PostEngagementTrigger,
        actionsSwapped: Bool,
        share: PostShareAction,
        quote: PostQuoteAction
    ) {
        #expect(
            PostEngagementAccessPolicy.share(
                trigger,
                isAuthenticated: true,
                actionsSwapped: actionsSwapped,
                confirmsFirst: false
            ) == share
        )
        #expect(
            PostEngagementAccessPolicy.quote(trigger, isAuthenticated: true, actionsSwapped: actionsSwapped) == quote
        )
    }

    /// Confirming, or retrying after a failure, must not ask again.
    @Test(arguments: [
        (PostEngagementTrigger.tap, false, PostShareAction.confirm),
        (.longPress, false, .viewShares),
        (.longPress, true, .confirm),
        (.confirmed, false, .toggle),
        (.confirmed, true, .toggle)
    ])
    func confirmationIsAskedOnce(trigger: PostEngagementTrigger, actionsSwapped: Bool, expected: PostShareAction) {
        #expect(
            PostEngagementAccessPolicy.share(
                trigger,
                isAuthenticated: true,
                actionsSwapped: actionsSwapped,
                confirmsFirst: true
            ) == expected
        )
    }
}
