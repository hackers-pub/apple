import Foundation
@testable import HackersPub
import Testing

@MainActor
@Suite("Search sections")
struct SearchSectionsTests {
    private func sections(_ session: SearchSession) -> SearchSections {
        SearchSections(
            session: session,
            directActors: session.directActors,
            relatedActors: session.relatedActors,
            posts: session.posts
        )
    }

    @Test("UX-5i: a first search shows no section until it has results")
    func loading() async {
        var pending: CheckedContinuation<SearchResults, Never>?
        let session = SearchSession(request: { _ in await withCheckedContinuation { pending = $0 } }, debounce: .zero)
        session.submit("swift")
        await expectEventually { pending != nil }
        #expect(session.isLoading)
        #expect(sections(session).isEmpty)

        pending?.resume(returning: SearchResults(posts: [.resolvedPost(id: "a", url: "")]))
        await expectEventually { !session.isLoading }
        #expect(sections(session).showsPosts)
        #expect(!sections(session).showsAccounts)
        #expect(!sections(session).showsRelatedAccounts)
    }

    @Test("Hidden posts do not end the search while more pages follow")
    func hiddenPosts() async {
        let session = SearchSession(request: { _ in
            SearchResults(posts: [.resolvedPost(id: "a", url: "")], nextPostsCursor: "next")
        }, debounce: .zero)
        session.submit("swift")
        await expectEventually { !session.posts.isEmpty }
        #expect(SearchSections(session: session, directActors: [], relatedActors: [], posts: []).showsPosts)
    }

    @Test("Someone blocked from their profile leaves the results")
    func blockedAccounts() {
        let results = ["alice", "bob"].map { id in
            SearchResultType.actor(SearchActor(id: id, name: nil, handle: "@\(id)@example.com", avatarURL: ""))
        }
        let visibility = makeVisibility()
        #expect(visibility.withoutBlocked(results) == results)

        visibility.block("bob")

        #expect(visibility.withoutBlocked(results) == [results[0]])
    }
}
