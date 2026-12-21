@preconcurrency import Apollo
import Foundation

enum ActivityPubResolvedDestination: Equatable, Sendable {
    case profile(handle: String)
    case post(id: String)
}

enum DeepLinkActivityPubResolver {
    struct Dependencies: Sendable {
        let searchObjectURL: @Sendable (String) async throws -> String?
        let resolvePostByHandleAndUUID: @Sendable (String, String) async throws -> String?
        let resolveArticleByYearAndSlug: @Sendable (String, String, String) async throws -> String?
        let resolvePostByURL: @Sendable (String) async throws -> String?

        static let live = Self(
            searchObjectURL: { query in
                let response = try await apolloClient.fetch(
                    query: HackersPub.SearchObjectQuery(query: query),
                    cachePolicy: .networkOnly
                )
                if let error = response.errors?.first {
                    throw error
                }
                return response.data?.searchObject?.asSearchedObject?.url
            },
            resolvePostByHandleAndUUID: { handle, uuid in
                try await DeepLinkPostResolver.fetchPostID(handle: handle, uuid: uuid)
            },
            resolveArticleByYearAndSlug: { handle, year, slug in
                try await DeepLinkPostResolver.fetchArticleID(
                    handle: handle,
                    year: year,
                    slug: slug
                )
            },
            resolvePostByURL: { url in
                try await DeepLinkPostResolver.resolvePostID(for: url)
            }
        )
    }

    private static let baseOrigin = URL(string: "https://hackers.pub")!

    static func resolve(
        pageURL: String,
        activityPubURL: String?,
        dependencies: Dependencies = .live
    ) async throws -> ActivityPubResolvedDestination? {
        let candidates = candidateQueries(pageURL: pageURL, activityPubURL: activityPubURL)
        guard !candidates.isEmpty else { return nil }

        var matchedObjectURL: String?
        var matchedCandidate: String?
        var firstError: (any Error)?

        for candidate in candidates {
            try Task.checkCancellation()
            do {
                if let searchedURL = try await dependencies.searchObjectURL(candidate),
                   !searchedURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                {
                    matchedObjectURL = searchedURL
                    matchedCandidate = candidate
                    break
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if firstError == nil {
                    firstError = error
                }
            }
        }

        guard let matchedObjectURL else {
            if let firstError {
                throw firstError
            }
            return nil
        }

        guard let normalizedURL = normalizedHackersPubURL(from: matchedObjectURL),
              let route = HackersPubURLRouter.resolve(normalizedURL)
        else {
            return nil
        }

        switch route {
        case let .profile(handle):
            return .profile(handle: handle)
        case let .postURL(postURLString):
            if let postID = try await resolvePostID(
                resolvedPostURL: normalizedURL,
                postURLString: postURLString,
                matchedCandidate: matchedCandidate,
                pageURL: pageURL,
                dependencies: dependencies
            ) {
                return .post(id: postID)
            }
            return nil
        case .activityPubObject, .newsStory, .signInVerification, .tagSearch:
            return nil
        }
    }

    static func candidateQueries(pageURL: String, activityPubURL: String?) -> [String] {
        var result: [String] = []
        if let activityPubURL, !activityPubURL.isEmpty {
            result.append(activityPubURL)
        }
        if !pageURL.isEmpty, !result.contains(pageURL) {
            result.append(pageURL)
        }
        return result
    }

    static func normalizedHackersPubURL(from searchedURL: String) -> URL? {
        let trimmed = searchedURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let resolved: URL?
        if trimmed.hasPrefix("/") {
            resolved = URL(string: trimmed, relativeTo: baseOrigin)?.absoluteURL
        } else {
            resolved = URL(string: trimmed)
        }

        guard let resolved, HackersPubURLRouter.isHackersPubWebURL(resolved) else {
            return nil
        }
        return resolved
    }

    private static func resolvePostID(
        resolvedPostURL: URL,
        postURLString: String,
        matchedCandidate: String?,
        pageURL: String,
        dependencies: Dependencies
    ) async throws -> String? {
        try Task.checkCancellation()
        if let parsed = DeepLinkPostResolver.parsedHandleAndUUID(from: resolvedPostURL),
           let postID = try await dependencies.resolvePostByHandleAndUUID(parsed.handle, parsed.uuid)
        {
            return postID
        }

        try Task.checkCancellation()
        if let parsed = DeepLinkPostResolver.parsedArticlePath(from: resolvedPostURL),
           let articleID = try await dependencies.resolveArticleByYearAndSlug(
               parsed.handle,
               parsed.year,
               parsed.slug
           )
        {
            return articleID
        }

        var fallbackURLs: [String] = []
        for candidate in [matchedCandidate, pageURL, postURLString] {
            if let candidate, !candidate.isEmpty, !fallbackURLs.contains(candidate) {
                fallbackURLs.append(candidate)
            }
        }

        for fallbackURL in fallbackURLs {
            try Task.checkCancellation()
            if let postID = try await dependencies.resolvePostByURL(fallbackURL) {
                return postID
            }
        }

        return nil
    }
}
