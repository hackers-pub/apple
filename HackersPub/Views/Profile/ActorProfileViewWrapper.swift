import Apollo
import SwiftUI

extension ActorProfileDestinationPresentation {
    func shouldLoadProfile(
        hasActor: Bool,
        contextChanged: Bool,
        refreshFailure: ActorProfileDestinationFailure?
    ) -> Bool {
        !hasActor || contextChanged || self != .loaded || refreshFailure != nil
    }
}

struct ActorProfileViewWrapper: View {
    let handle: String

    @Environment(AuthManager.self) private var authManager
    @State private var actor: ProfileActor?
    @State private var presentation: ActorProfileDestinationPresentation = .idle
    @State private var refreshFailure: ActorProfileDestinationFailure?
    @State private var destinationLoadCoordinator = ActorProfileDestinationLoadCoordinator()

    private var destinationContext: ActorProfileDestinationContext {
        ActorProfileDestinationContext(
            handle: handle,
            accountID: authManager.accountIdentity?.id
        )
    }

    var body: some View {
        Group {
            if let actor {
                ActorProfileView(actor: actor)
                    .id(actor.id)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if let refreshFailure {
                            InlineLoadFailureView(message: refreshFailure.localizedMessage) {
                                retryLatestDestination()
                            }
                        }
                    }
            } else {
                switch presentation {
                case .idle, .loading, .loaded:
                    ProgressView(
                        NSLocalizedString(
                            "profile.destination.loading",
                            comment: "Profile destination loading"
                        )
                    )
                case let .failed(failure):
                    LoadFailureView(message: failure.localizedMessage) {
                        retryLatestDestination()
                    }
                }
            }
        }
        .task(id: destinationContext) {
            await loadProfile(for: destinationContext)
        }
        .toolbar(.hidden, for: .tabBar)
    }

    private func beginLoad(for context: ActorProfileDestinationContext) -> ActorProfileDestinationRequest? {
        let contextChanged = destinationLoadCoordinator.context != context
        guard presentation.shouldLoadProfile(
            hasActor: actor != nil,
            contextChanged: contextChanged,
            refreshFailure: refreshFailure
        ) else {
            return nil
        }
        let request = destinationLoadCoordinator.begin(context: context)
        if contextChanged {
            actor = nil
            refreshFailure = nil
        }
        if actor == nil {
            presentation = .loading
        } else {
            refreshFailure = nil
        }
        return request
    }

    private func loadProfile(for context: ActorProfileDestinationContext) async {
        guard let request = beginLoad(for: context) else { return }
        let visibility = PostRowVisibility()
        let postGeneration = visibility.interactions.beginFetch()
        let relationshipGeneration = visibility.relationships.beginFetch()

        do {
            let response = try await apolloClient.fetch(
                query: HackersPub.ActorByHandleQuery(
                    handle: context.handle,
                    after: nil,
                    before: nil,
                    first: 20,
                    last: nil
                ),
                cachePolicy: .networkOnly
            )
            try Task.checkCancellation()
            guard isCurrent(request, for: context) else {
                return
            }
            if response.errors?.first != nil {
                applyFailure(.graphQL, for: request, context: context)
                return
            }
            guard let actorData = response.data?.actorByHandle else {
                applyFailure(.notFound, for: request, context: context)
                return
            }
            guard context.matches(handle: actorData.handle) else {
                applyFailure(.notFound, for: request, context: context)
                return
            }
            guard destinationLoadCoordinator.finish(request) else {
                return
            }

            visibility.seed(
                actorData.posts.edges.map(\.node.fragments.postFields),
                generation: postGeneration
            )
            visibility.relationships.seed(
                ActorRelationshipSnapshot(actorData.fragments.relationshipFields),
                generation: relationshipGeneration
            )
            actor = actorData
            presentation = .loaded
            refreshFailure = nil
        } catch is CancellationError {
            finishCancellation(for: request, context: context)
        } catch {
            applyFailure(.transport, for: request, context: context)
        }
    }

    private func retryLatestDestination() {
        let context = destinationContext
        Task {
            await loadProfile(for: context)
        }
    }

    private func isCurrent(
        _ request: ActorProfileDestinationRequest,
        for context: ActorProfileDestinationContext
    ) -> Bool {
        destinationLoadCoordinator.isCurrent(request) && destinationContext == context
    }

    private func applyFailure(
        _ failure: ActorProfileDestinationFailure,
        for request: ActorProfileDestinationRequest,
        context: ActorProfileDestinationContext
    ) {
        guard isCurrent(request, for: context),
              destinationLoadCoordinator.finish(request)
        else {
            return
        }

        if actor == nil {
            presentation = .failed(failure)
        } else {
            refreshFailure = failure
        }
    }

    private func finishCancellation(
        for request: ActorProfileDestinationRequest,
        context: ActorProfileDestinationContext
    ) {
        guard isCurrent(request, for: context),
              destinationLoadCoordinator.finish(request)
        else {
            return
        }

        if actor == nil {
            presentation = .idle
        }
    }
}
