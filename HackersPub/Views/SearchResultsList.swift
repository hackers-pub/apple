import SwiftUI

/// Which parts of the results have something to show.
struct SearchSections: Equatable {
    var showsAccounts = false
    var showsRelatedAccounts = false
    var showsPosts = false

    var isEmpty: Bool {
        !showsAccounts && !showsRelatedAccounts && !showsPosts
    }

    @MainActor
    init(
        session: SearchSession,
        directActors: [SearchResultType],
        relatedActors: [SearchResultType],
        posts: [SearchResultType]
    ) {
        showsAccounts = !directActors.isEmpty || session.failureMessage(for: .accounts) != nil
        showsRelatedAccounts = !relatedActors.isEmpty
        // Hidden rows can leave the list empty while more pages follow.
        let hasMorePosts = !session.isLoading && session.loader.phase != .exhausted
        showsPosts = !posts.isEmpty || hasMorePosts || session.failureMessage(for: .posts) != nil
    }
}

extension PostRowVisibility {
    /// Results stay on screen while someone visits a profile and blocks it there.
    func withoutBlocked(_ results: [SearchResultType]) -> [SearchResultType] {
        let blocked = relationships.blockedActorIDs
        return results.filter { result in
            if case let .actor(actor) = result { !blocked.contains(actor.id) } else { true }
        }
    }
}

struct SearchResultsList: View {
    let session: SearchSession
    let visibility: PostRowVisibility

    var body: some View {
        let directActors = visibility.withoutBlocked(session.directActors)
        let relatedActors = visibility.withoutBlocked(session.relatedActors)
        let posts = session.posts.filter { !visibility.isHidden($0.postRowSubject) }
        let sections = SearchSections(
            session: session,
            directActors: directActors,
            relatedActors: relatedActors,
            posts: posts
        )

        if sections.isEmpty, !session.isLoading {
            ContentUnavailableView(
                NSLocalizedString("search.noResults.title", comment: "No search results title"),
                systemImage: "magnifyingglass",
                description: Text(
                    NSLocalizedString("search.noResults.description", comment: "No search results description")
                )
            )
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if session.isLoading {
                        ProgressView(NSLocalizedString("timeline.loading", comment: "Loading indicator"))
                            .frame(maxWidth: .infinity)
                            .padding()
                    }

                    if let errorMessage = session.errorMessage {
                        InlineLoadFailureView(message: errorMessage, retry: session.retry)
                    }

                    if sections.showsAccounts {
                        SearchSectionHeader(title: NSLocalizedString("search.accounts", comment: "Accounts section"))
                        rows(directActors)
                        failure(of: .accounts)
                    }

                    if sections.showsRelatedAccounts {
                        SearchSectionHeader(
                            title: NSLocalizedString("search.relatedAccounts", comment: "Related accounts section")
                        )
                        rows(relatedActors)
                    }

                    if sections.showsPosts {
                        SearchSectionHeader(title: NSLocalizedString("search.posts", comment: "Posts section"))
                        rows(posts)
                        if !session.isLoading {
                            PagingFooter(loader: session.loader)
                        }
                        failure(of: .posts)
                    }
                }
                .readableFeedWidth()
            }
        }
    }

    private func rows(_ results: [SearchResultType]) -> some View {
        ForEach(results, id: \.id) { result in
            VStack(alignment: .leading, spacing: 0) {
                if case .resolvedPost = result {
                    NavigationLink(value: result.navigationPlan.destination) {
                        SearchResultRow(result: result)
                            .padding()
                    }
                } else {
                    SearchResultRow(result: result)
                        .padding()
                }
                Divider()
            }
        }
    }

    @ViewBuilder
    private func failure(of section: SearchResultSection) -> some View {
        if let message = session.failureMessage(for: section) {
            InlineLoadFailureView(message: message, retry: session.retry)
        }
    }
}

private struct SearchSectionHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.footnote.bold())
            .foregroundStyle(.secondaryText)
            .textCase(.uppercase)
            .padding(.horizontal)
            .padding(.top, 16)
            .padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
    }
}
