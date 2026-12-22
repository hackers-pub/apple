import Foundation
@testable import HackersPub
import Testing

struct ActorProfileDestinationStateTests {
    @Test func returningToTheLoadedDestinationSkipsTheNetworkRequest() {
        #expect(!ActorProfileDestinationPresentation.loaded.shouldLoadProfile(
            hasActor: true,
            contextChanged: false,
            refreshFailure: nil
        ))
    }

    @Test func destinationLoadsAfterContextSwitchCancellationOrRefreshFailure() {
        #expect(ActorProfileDestinationPresentation.loaded.shouldLoadProfile(
            hasActor: true,
            contextChanged: true,
            refreshFailure: nil
        ))
        #expect(ActorProfileDestinationPresentation.idle.shouldLoadProfile(
            hasActor: false,
            contextChanged: false,
            refreshFailure: nil
        ))
        #expect(ActorProfileDestinationPresentation.loaded.shouldLoadProfile(
            hasActor: true,
            contextChanged: false,
            refreshFailure: .transport
        ))
    }

    @Test func changingTheHandleInvalidatesTheOlderDestinationRequest() {
        var coordinator = ActorProfileDestinationLoadCoordinator()
        let first = coordinator.begin(
            context: ActorProfileDestinationContext(handle: "@first@example.com", accountID: "account-a")
        )
        let second = coordinator.begin(
            context: ActorProfileDestinationContext(handle: "@second@example.com", accountID: "account-a")
        )

        #expect(!coordinator.isCurrent(first))
        #expect(coordinator.isCurrent(second))
        #expect(first.generation < second.generation)
    }

    @Test func retryForTheSameHandleStillRejectsTheOlderCompletion() {
        var coordinator = ActorProfileDestinationLoadCoordinator()
        let context = ActorProfileDestinationContext(handle: "@actor@example.com", accountID: "account-a")
        let first = coordinator.begin(context: context)
        let retry = coordinator.begin(context: context)

        #expect(!coordinator.isCurrent(first))
        #expect(coordinator.isCurrent(retry))
        #expect(retry.generation > first.generation)
    }

    @Test func accountChangesInvalidateResponsesStartedForThePreviousViewer() {
        var coordinator = ActorProfileDestinationLoadCoordinator()
        let oldRequest = coordinator.begin(
            context: ActorProfileDestinationContext(handle: "@actor@example.com", accountID: "account-a")
        )
        let currentRequest = coordinator.begin(
            context: ActorProfileDestinationContext(handle: "@actor@example.com", accountID: "account-b")
        )

        #expect(!coordinator.isCurrent(oldRequest))
        #expect(coordinator.isCurrent(currentRequest))
    }

    @Test func typedFailuresKeepNotFoundSeparateFromTransientFailures() {
        #expect(ActorProfileDestinationFailure.notFound != .graphQL)
        #expect(ActorProfileDestinationFailure.graphQL != .transport)
        #expect(ActorProfileDestinationFailure.notFound.localizationKey == "profile.destination.error.notFound")
        #expect(ActorProfileDestinationFailure.graphQL.localizationKey == "profile.destination.error.unavailable")
        #expect(ActorProfileDestinationFailure.transport.localizationKey == "profile.destination.error.unavailable")
    }

    @Test func destinationContextMatchesCanonicalHandleSpellingsOnly() {
        let context = ActorProfileDestinationContext(handle: " @Alice@Example.COM ", accountID: nil)

        #expect(context.matches(handle: "alice@example.com"))
        #expect(context.matches(handle: "@@ALICE@EXAMPLE.COM"))
        #expect(!context.matches(handle: "bob@example.com"))
    }
}
