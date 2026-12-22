import Foundation
@testable import HackersPub
import Testing

struct ActorProfileTabRequestTests {
    @Test func switchingActorsRejectsEveryLateCompletionFromTheSuspendedActor() throws {
        for kind in ActorProfileTabRequestKind.allCases {
            var coordinator = ActorProfileTabRequestCoordinator(actorID: "actor-a")
            let optionalRequest = coordinator.begin(kind)
            let request = try #require(optionalRequest)
            var visibleActorState = "actor-b"

            coordinator.reset(actorID: "actor-b")
            if coordinator.isCurrent(request) {
                visibleActorState = "late-actor-a-\(kind)"
            }

            #expect(visibleActorState == "actor-b")
            #expect(!coordinator.isCurrent(request))
            let didFinish = coordinator.finish(request)
            #expect(!didFinish)
        }
    }

    @Test func switchingAwayAndBackStillRejectsTheOriginalActorsRequest() throws {
        var coordinator = ActorProfileTabRequestCoordinator(actorID: "actor-a")
        let optionalOriginal = coordinator.begin(.initial)
        let original = try #require(optionalOriginal)

        coordinator.reset(actorID: "actor-b")
        coordinator.reset(actorID: "actor-a")
        let optionalCurrent = coordinator.begin(.initial)
        let current = try #require(optionalCurrent)

        #expect(original.actorID == current.actorID)
        #expect(original.generation < current.generation)
        #expect(original.requestID < current.requestID)
        #expect(!coordinator.isCurrent(original))
        #expect(coordinator.isCurrent(current))
    }

    @Test func everySupplementalLoadKindCarriesIdentityGenerationAndAUniqueRequestID() throws {
        var coordinator = ActorProfileTabRequestCoordinator(actorID: "actor-a")
        var requestIDs: Set<UInt64> = []

        for kind in ActorProfileTabRequestKind.allCases {
            let optionalRequest = coordinator.begin(kind)
            let request = try #require(optionalRequest)
            #expect(request.actorID == "actor-a")
            #expect(request.generation == coordinator.generation)
            #expect(request.kind == kind)
            requestIDs.insert(request.requestID)
            let didFinish = coordinator.finish(request)
            #expect(didFinish)
        }

        #expect(requestIDs.count == ActorProfileTabRequestKind.allCases.count)
    }

    @Test func refreshDoesNotStartUntilTheCurrentSupplementalRequestFinishes() throws {
        var coordinator = ActorProfileTabRequestCoordinator(actorID: "actor-a")
        let initialRequest = coordinator.begin(.initial)
        let initial = try #require(initialRequest)

        #expect(coordinator.begin(.refresh) == nil)
        #expect(coordinator.isCurrent(initial))
        let didFinish = coordinator.finish(initial)
        #expect(didFinish)

        let refreshRequest = coordinator.begin(.refresh)
        let refresh = try #require(refreshRequest)
        #expect(refresh.kind == .refresh)
        #expect(refresh.generation == initial.generation + 1)
    }

    @Test func cancellingAnActiveRequestLetsTheReplacementStartBeforeTheOldTaskFinishes() throws {
        var coordinator = ActorProfileTabRequestCoordinator(actorID: "actor-a")
        let initialRequest = coordinator.begin(.initial)
        let initial = try #require(initialRequest)

        coordinator.cancelActive()
        #expect(!coordinator.isCurrent(initial))
        let replacementRequest = coordinator.begin(.initial)
        let replacement = try #require(replacementRequest)

        #expect(replacement.actorID == initial.actorID)
        #expect(replacement.generation == initial.generation + 1)
        let didFinishInitial = coordinator.finish(initial)
        #expect(!didFinishInitial)
        #expect(coordinator.isCurrent(replacement))
        let didFinishReplacement = coordinator.finish(replacement)
        #expect(didFinishReplacement)
    }
}
